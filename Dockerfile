# syntax=docker/dockerfile:1
# Builds the examples/blog application. Requires the repository root as build context
# because the example uses local path dependencies on packages/jaspr_next*.

FROM dart:stable AS build

# Install CA certificates, curl and the standalone Tailwind CSS CLI.
# The jaspr_next build runs `tailwindcss` to compile web/*.tw.css.
RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates curl \
    && rm -rf /var/lib/apt/lists/* \
    && case "$(dpkg --print-architecture)" in \
         amd64) TW_ARCH=x64 ;; \
         arm64) TW_ARCH=arm64 ;; \
         *) echo "Unsupported architecture: $(dpkg --print-architecture)" >&2; exit 1 ;; \
       esac \
    && curl -fsSL "https://github.com/tailwindlabs/tailwindcss/releases/latest/download/tailwindcss-linux-${TW_ARCH}" \
       -o /usr/local/bin/tailwindcss \
    && chmod +x /usr/local/bin/tailwindcss

WORKDIR /app/examples/blog

COPY packages/ /app/packages/
COPY examples/blog/ /app/examples/blog/

RUN dart pub get

# Skip prerender at image build time: it needs a migrated, seeded PostgreSQL.
RUN dart run jaspr_next_cli build --skip-prerender

# Database CLI used by the one-shot `migrate` service in docker-compose.yml.
RUN dart compile exe lib/db.dart -o build/jaspr_next/db

FROM scratch

# Copy the runtime libraries required by compiled Dart executables.
COPY --from=build /runtime/ /
COPY --from=build /app/examples/blog/build/jaspr_next/ /app/

WORKDIR /app

ENV PORT=8080
ENV JASPR_NEXT_DEBUG=false

EXPOSE 8080

CMD ["./server"]
