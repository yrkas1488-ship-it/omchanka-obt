#!/usr/bin/env bash
set -Eeuo pipefail
VERSION=v0.1.1.8
REPO=yrkas1488-ship-it/omchanka-obt
die() { printf '%s\n' "$*" >&2; exit 1; }
[[ $EUID == 0 ]] || die 'Запусти команду от root.'
[[ $(uname -s) == Linux ]] || die 'Нужен Linux.'
case $(uname -m) in
  x86_64) arch=amd64 ;;
  aarch64|arm64) arch=arm64 ;;
  *) die 'Поддерживаются amd64 и arm64.' ;;
esac
command -v apt-get >/dev/null || die 'Поддерживаются Ubuntu и Debian.'
umask 077
if ! command -v openssl >/dev/null || ! command -v curl >/dev/null || ! command -v sha256sum >/dev/null; then
  apt-get update
  apt-get install -y curl ca-certificates coreutils openssl
fi
scratch=$(mktemp -d /tmp/omchanka-binary.XXXXXX)
trap 'rm -rf -- "$scratch"' EXIT
asset="omchanka-linux-$arch.tar.gz"
base="https://github.com/$REPO/releases/download/$VERSION"
echo "Скачиваем Омчанку $VERSION ($arch), без сборки Rust на сервере…"
curl -fL --retry 3 --connect-timeout 15 "$base/$asset" -o "$scratch/$asset"
curl -fL --retry 3 --connect-timeout 15 "$base/SHA256SUMS.txt" -o "$scratch/SHA256SUMS.txt"
cat > "$scratch/release.pem" <<'PUBLIC_KEY'
-----BEGIN PUBLIC KEY-----
MIIBojANBgkqhkiG9w0BAQEFAAOCAY8AMIIBigKCAYEAyVDB36yH4HVuzFlt+P+S
LZBMX2FveMAo16JnqPqHYbORQnI6FRwSGFoOZLzTe2mdExy/T31ED5JWLixpTPdu
f0fLixQHtXCN1YV5ZTLkGSREQunm79Zzgz+k2xArpRJSPclu2aEjqrFG+UGvfhlz
A0QDOT9QNB6FmikB+TNuV9Y+51yYrNOJWVwupL/xarUXu1g4ZnfHL4xPPda+fJNO
+L6+6N8rXKlgX2FfnE2ITeH7R/GqvuOsUUAUa/WLbgDN0S8xW02hsphEJ4VMZ+N4
CMkltTpx3Hau1LFPZNDMYkLyO6hEVddS7Qd2Jj/Reyyitcr7eyPpHzd+FQTjR39C
MvZ/msMWeqiqbRPUKn+DQufd5WUJI4u+6vCH32y+5sj6fcZN7TwjzM9dd1xlT53b
q94q8iqDE8rqrqAQxLlFAJ+UTswfrTC1jvmr1f0+Cpakf8AIxLD+5QMlUVM6h5Oy
MOYIm435UO1y/1O0LEpRyd06xDfp9Bwp1s8a4nlBza+fAgMBAAE=
-----END PUBLIC KEY-----
PUBLIC_KEY
curl -fL --retry 3 --connect-timeout 15 "$base/SHA256SUMS.txt.sig" -o "$scratch/manifest.sig"
openssl dgst -sha256 -verify "$scratch/release.pem" -signature "$scratch/manifest.sig" "$scratch/SHA256SUMS.txt" || die 'Подпись списка файлов недействительна.'
grep -Fxq "# version $VERSION" "$scratch/SHA256SUMS.txt" || die 'Подпись относится к другой версии.'
# Accept checksum files produced on either Linux or Windows.
sed -i 's/\r$//' "$scratch/SHA256SUMS.txt"
expected=$(awk -v file="$asset" '$2 == file {print $1}' "$scratch/SHA256SUMS.txt")
[[ $expected =~ ^[0-9a-f]{64}$ ]] || die 'Не найдена контрольная сумма сборки.'
printf '%s  %s\n' "$expected" "$scratch/$asset" | sha256sum -c -
tar -xzf "$scratch/$asset" -C "$scratch"
for file in "$scratch"/*.sh; do sed -i 's/\r$//' "$file"; done
bash "$scratch/install.sh" "$@"
