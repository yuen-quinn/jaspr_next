/// Quotes a SQL identifier with double quotes.
///
/// PostgreSQL and SQLite both accept this form. Embedded quotes are rejected
/// because the ORM never needs them.
String quoteSqlIdentifier(String identifier) {
  if (identifier.contains('"')) {
    throw ArgumentError.value(identifier, 'identifier', 'contains a quote');
  }
  return '"$identifier"';
}
