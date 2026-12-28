# Okey Kastet sunucusu (Railway ve her Docker barındırması için).
# Bağlam depo kökü olmalı: sunucu `OkeyEngine` paketini `../OkeyEngine` yolundan kullanır.

# ---- Derleme ----
FROM swift:6.4.2-noble AS build
RUN export DEBIAN_FRONTEND=noninteractive DEBCONF_NONINTERACTIVE_SEEN=true \
    && apt-get -q update \
    && apt-get -q install -y libjemalloc-dev curl \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /src
# Önce yalnızca paket tanımları: bağımlılıklar kod değişmedikçe önbellekten gelir.
COPY OkeyEngine/Package.swift OkeyEngine/Package.swift
COPY Server/Package.swift Server/Package.resolved Server/
# Test hedefi kalıba girmez; manifest geçerli kalsın diye boş bir dosya.
RUN mkdir -p OkeyEngine/Sources/OkeyEngine OkeyEngine/Tests/OkeyEngineTests Server/Tests/KastetServerTests \
    && touch Server/Tests/KastetServerTests/Placeholder.swift \
    && touch OkeyEngine/Sources/OkeyEngine/Placeholder.swift OkeyEngine/Tests/OkeyEngineTests/Placeholder.swift \
    && cd Server && swift package resolve

COPY OkeyEngine/Sources OkeyEngine/Sources
COPY Server/Sources Server/Sources
RUN rm -f OkeyEngine/Sources/OkeyEngine/Placeholder.swift
WORKDIR /src/Server
RUN swift build -c release --product KastetServer --static-swift-stdlib -Xlinker -ljemalloc

WORKDIR /staging
RUN cp "$(swift build --package-path /src/Server -c release --show-bin-path)/KastetServer" ./ \
    && cp /usr/libexec/swift/linux/swift-backtrace-static ./

# App Store satın almalarını doğrulamak için Apple kök sertifikaları.
RUN mkdir AppleRootCerts \
    && curl -fsSL -o AppleRootCerts/AppleIncRootCertificate.cer https://www.apple.com/appleca/AppleIncRootCertificate.cer \
    && curl -fsSL -o AppleRootCerts/AppleRootCA-G2.cer https://www.apple.com/certificateauthority/AppleRootCA-G2.cer \
    && curl -fsSL -o AppleRootCerts/AppleRootCA-G3.cer https://www.apple.com/certificateauthority/AppleRootCA-G3.cer

# ---- Çalıştırma ----
FROM ubuntu:noble
RUN export DEBIAN_FRONTEND=noninteractive DEBCONF_NONINTERACTIVE_SEEN=true \
    && apt-get -q update \
    && apt-get -q install -y libjemalloc2 ca-certificates tzdata libcurl4 \
    && rm -rf /var/lib/apt/lists/*

RUN useradd --user-group --create-home --system --skel /dev/null --home-dir /app kastet
WORKDIR /app
COPY --from=build --chown=kastet:kastet /staging /app
ENV SWIFT_BACKTRACE=enable=yes,sanitize=yes,threads=all,images=all,interactive=no,swift-backtrace=./swift-backtrace-static
USER kastet:kastet

# Port `PORT` ortam değişkeninden okunur (Railway verir); yoksa 8080.
EXPOSE 8080
ENTRYPOINT ["./KastetServer"]
CMD ["serve", "--env", "production"]
