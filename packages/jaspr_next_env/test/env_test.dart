import 'dart:io';

import 'package:jaspr_next_env/jaspr_next_env.dart';
import 'package:test/test.dart';

void main() {
  group('parseDotenv', () {
    test('parses basic assignments, comments, export and whitespace', () {
      final parsed = parseDotenv('''
# full line comment
  # indented comment

FOO=bar
export BAZ = qux
EMPTY=
SPACED =  hello world
WITH_EQUALS=a=b=c
URL=http://example.com
QUOTED_HASH="a # b" # trailing comment
UNQUOTED_HASH=value#not-comment # real comment
''');
      expect(parsed, {
        'FOO': 'bar',
        'BAZ': 'qux',
        'EMPTY': '',
        'SPACED': 'hello world',
        'WITH_EQUALS': 'a=b=c',
        'URL': 'http://example.com',
        'QUOTED_HASH': 'a # b',
        'UNQUOTED_HASH': 'value#not-comment',
      });
    });

    test('parses single and double quoted values, escapes and multiline', () {
      final parsed = parseDotenv(r'''
SINGLE='literal $VAR \n not expanded'
DOUBLE="line1\nline2\t\"quoted\""
ESCAPED_DOLLAR="cost \$5 and $VAR"
MULTILINE="first
second"
SINGLE_MULTILINE='first
second $VAR'
BOM=﻿ignored?
'''.replaceFirst('BOM=﻿ignored?', ''));
      expect(parsed['SINGLE'], r'literal $VAR \n not expanded');
      expect(parsed['DOUBLE'], 'line1\nline2\t"quoted"');
      expect(parsed['ESCAPED_DOLLAR'], r'cost $5 and ');
      expect(parsed['MULTILINE'], 'first\nsecond');
      expect(parsed['SINGLE_MULTILINE'], 'first\nsecond \$VAR');
    });

    test('strips BOM and normalizes CRLF', () {
      final parsed = parseDotenv('\ufeffA=1\r\nB="two\r\nlines"\r\nC=3');
      expect(parsed, {'A': '1', 'B': 'two\nlines', 'C': '3'});
    });

    test('later assignments in the same file win', () {
      expect(parseDotenv('A=1\nA=2'), {'A': '2'});
    });

    test('ignores invalid lines', () {
      expect(parseDotenv('NOT A LINE\nA=1\n=missing-key'), {'A': '1'});
    });

    test('expands variables against earlier keys and environment', () {
      final parsed = parseDotenv(
        r'''
ROOT=/srv
APP=$ROOT/app
NESTED=${APP}/bin
QUOTED="$ROOT/quoted"
FROM_ENV=$PROCESS_ONLY
REF_ENV=${PROCESS_ONLY}
''',
        environment: const {'PROCESS_ONLY': 'external'},
      );
      expect(parsed['APP'], '/srv/app');
      expect(parsed['NESTED'], '/srv/app/bin');
      expect(parsed['QUOTED'], '/srv/quoted');
      expect(parsed['FROM_ENV'], 'external');
      expect(parsed['REF_ENV'], 'external');
    });

    test('environment values win over file values during expansion', () {
      final parsed = parseDotenv(
        'A=file\nB=\$A\nC=\${A}',
        environment: const {'A': 'env'},
      );
      expect(parsed['A'], 'file');
      expect(parsed['B'], 'env');
      expect(parsed['C'], 'env');
    });

    test('supports default and alternate expansion operators', () {
      final parsed = parseDotenv(
        r'''
MISSING=$UNSET
WITH_DEFAULT=${UNSET:-fallback}
GIVEN=${SET:-fallback}
EMPTY_DEFAULT=${EMPTY_VAL:-fallback}
DASH_DEFAULT=${UNSET-fallback}
DASH_KEEPS_EMPTY=${EMPTY_VAL-fallback}
ALT=${SET:+alternate}
ALT_EMPTY=${EMPTY_VAL:+alternate}
PLUS=${SET+alternate}
NESTED_DEFAULT=${UNSET:-${SET}}
LITERAL=${not valid}
''',
        environment: const {'SET': 'value', 'EMPTY_VAL': ''},
      );
      expect(parsed['MISSING'], '');
      expect(parsed['WITH_DEFAULT'], 'fallback');
      expect(parsed['GIVEN'], 'value');
      expect(parsed['EMPTY_DEFAULT'], 'fallback');
      expect(parsed['DASH_DEFAULT'], 'fallback');
      expect(parsed['DASH_KEEPS_EMPTY'], '');
      expect(parsed['ALT'], 'alternate');
      expect(parsed['ALT_EMPTY'], '');
      expect(parsed['PLUS'], 'alternate');
      expect(parsed['NESTED_DEFAULT'], 'value');
      expect(parsed['LITERAL'], r'${not valid}');
    });

    test('can disable expansion', () {
      final parsed = parseDotenv(
        'A=\$B\nB="literal \$B"',
        expand: false,
      );
      expect(parsed['A'], r'$B');
      expect(parsed['B'], r'literal $B');
    });
  });

  group('expandEnvVariables', () {
    test('expands and escapes dollar signs', () {
      expect(
        expandEnvVariables(
          r'$A ${B} ${C:-x} \$A',
          environment: const {'A': 'a', 'B': 'b'},
        ),
        r'a b x $A',
      );
    });

    test('limits recursive expansion', () {
      final result = expandEnvVariables(
        r'$LOOP',
        environment: const {'LOOP': r'$LOOP'},
      );
      expect(result, isA<String>());
    });
  });

  group('loadEnvConfig', () {
    late Directory temp;

    setUp(() {
      temp = Directory.systemTemp.createTempSync('jaspr_next_env_test_');
      Env.autoLoad = false;
      Env.reset();
    });

    tearDown(() {
      Env.reset();
      Env.autoLoad = true;
      if (temp.existsSync()) temp.deleteSync(recursive: true);
    });

    File write(String name, String content) =>
        File('${temp.path}${Platform.pathSeparator}$name')
          ..writeAsStringSync(content);

    test('loads files in Next.js precedence order', () {
      write('.env', 'A=base\nB=base\nC=base\nD=base\nE=base');
      write('.env.local', 'A=local\nB=local\nC=local\nD=local');
      write('.env.production', 'A=prod\nB=prod\nC=prod');
      write('.env.production.local', 'A=prodlocal\nB=prodlocal');

      final loaded = loadEnvConfig(
        temp.path,
        mode: 'production',
        dev: false,
        processEnv: const {},
      );
      expect(loaded['A'], 'prodlocal');
      expect(loaded['B'], 'prodlocal');
      expect(loaded['C'], 'local');
      expect(loaded['D'], 'local');
      expect(loaded['E'], 'base');
      expect(loaded.files, [
        '.env.production.local',
        '.env.local',
        '.env.production',
        '.env',
      ]);
      expect(loaded.fileValues.keys, unorderedEquals(['A', 'B', 'C', 'D', 'E']));
    });

    test('process environment overrides every file', () {
      write('.env', 'A=file\nB=file');
      write('.env.development.local', 'A=local');
      final loaded = loadEnvConfig(
        temp.path,
        dev: true,
        processEnv: const {'A': 'process'},
      );
      expect(loaded['A'], 'process');
      expect(loaded['B'], 'file');
      expect(loaded.fileValues, {'B': 'file'});
      expect(loaded['NODE_ENV'], 'development');
    });

    test('skips .env.local in test mode and loads .env.test', () {
      write('.env', 'A=base\nB=base\nC=base');
      write('.env.local', 'A=local\nB=local');
      write('.env.test', 'A=test');
      write('.env.test.local', 'C=testlocal');

      final loaded = loadEnvConfig(
        temp.path,
        dev: true,
        processEnv: const {'NODE_ENV': 'test'},
      );
      expect(loaded['A'], 'test');
      expect(loaded['B'], 'base');
      expect(loaded['C'], 'testlocal');
      expect(loaded.files, ['.env.test.local', '.env.test', '.env']);
    });

    test('expands values across files and process environment', () {
      write('.env', 'ROOT=/srv\nAPP=\$ROOT/app\nEXT=\$EXTERNAL');
      write('.env.local', 'NESTED=\${APP}/bin\nOVERRIDDEN=\$EXTERNAL/over');
      final loaded = loadEnvConfig(
        temp.path,
        dev: true,
        processEnv: const {'EXTERNAL': 'outer'},
      );
      expect(loaded['APP'], '/srv/app');
      expect(loaded['NESTED'], '/srv/app/bin');
      expect(loaded['EXT'], 'outer');
      expect(loaded['OVERRIDDEN'], 'outer/over');
    });

    test('logs loaded files and exposes NEXT_PUBLIC_ values', () {
      write('.env', 'NEXT_PUBLIC_URL=http://localhost\nSECRET=hidden');
      final messages = <String>[];
      final loaded = loadEnvConfig(
        temp.path,
        processEnv: const {},
        log: messages.add,
      );
      expect(messages, ['Loaded env from .env']);
      expect(loaded.publicValues, {'NEXT_PUBLIC_URL': 'http://localhost'});
    });

    test('installs as Env.current by default and supports env helpers', () {
      write('.env', 'DATABASE_URL=postgres://db\nEMPTY=');
      final loaded = loadEnvConfig(
        temp.path,
        dev: true,
        processEnv: const {},
      );
      expect(Env.current, same(loaded));
      expect(env('DATABASE_URL'), 'postgres://db');
      expect(env('MISSING', defaultValue: 'fallback'), 'fallback');
      expect(envOrNull('MISSING'), isNull);
      expect(envOrNull('EMPTY', defaultValue: 'fallback'), '');
      expect(() => env('MISSING'), throwsA(isA<EnvNotFoundException>()));
      expect(loaded.require('DATABASE_URL'), 'postgres://db');
      expect(loaded.has('DATABASE_URL'), isTrue);
      expect(loaded.has('MISSING'), isFalse);
      expect(loaded.publicValues, isEmpty);
    });

    test('does not install when install is false', () {
      write('.env', 'A=1');
      final loaded = loadEnvConfig(
        temp.path,
        dev: true,
        install: false,
        processEnv: const {},
      );
      expect(loaded['A'], '1');
      expect(Env.current, isNot(same(loaded)));
    });

    test('loadEnvFile loads one explicit file', () {
      final path = write('.env.custom', 'A=1\nB=\$A-2').path;
      final loaded = loadEnvFile(
        path,
        processEnv: const {'B': 'from-process'},
        log: (_) {},
      );
      expect(loaded['A'], '1');
      expect(loaded['B'], 'from-process');
      expect(loaded.files, ['.env.custom']);
      expect(Env.current, same(loaded));
    });

    test('Env.current lazily auto-loads from the current directory', () {
      write('.env', 'AUTO_LOADED=yes');
      Env.autoLoad = true;
      Env.reset();
      final previous = Directory.current;
      try {
        Directory.current = temp.path;
        expect(env('AUTO_LOADED'), 'yes');
      } finally {
        Directory.current = previous;
      }
    });
  });
}
