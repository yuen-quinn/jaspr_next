# syntax=docker/dockerfile:1

FROM dart:stable AS build

# Install git (for git dependencies), CA certificates, curl and the Tailwind CLI.
RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates curl git \
    && rm -rf /var/lib/apt/lists/* \
    && case "$(dpkg --print-architecture)" in \
         amd64) TW_ARCH=x64 ;; \
         arm64) TW_ARCH=arm64 ;; \
         *) echo "Unsupported architecture: $(dpkg --print-architecture)" >&2; exit 1 ;; \
       esac \
    && curl -fsSL "https://github.com/tailwindlabs/tailwindcss/releases/latest/download/tailwindcss-linux-${TW_ARCH}" \
       -o /usr/local/bin/tailwindcss \
    && chmod +x /usr/local/bin/tailwindcss

WORKDIR /app

COPY . .
RUN dart pub get

# Prerendering needs database access; skip it so the image builds without a database.
RUN dart run jaspr_next_cli build --skip-prerender

# Database CLI (e.g. `./db migrate`) for running migrations in the container.
RUN dart compile exe lib/db.dart -o build/jaspr_next/db

FROM scratch

# Copy the runtime libraries required by compiled Dart executables.
COPY --from=build /runtime/ /
COPY --from=build /app/build/jaspr_next/ /app/

WORKDIR /app

ENV PORT=8080
ENV JASPR_NEXT_DEBUG=false

EXPOSE 8080

CMD ["./server"]
