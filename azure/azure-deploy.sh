#!/usr/bin/env bash
# =====================================================================
#  IRONPULSE · Spor Salonu Otomasyonu — Azure kurulum scripti
# ---------------------------------------------------------------------
#  Kurulan kaynaklar (hepsi tek bir kaynak grubunda):
#    1. Azure SQL Server + SporSalonuDB  (ücretsiz teklif / serverless)
#    2. App Service planı (F1, ücretsiz, Linux) + Web App (.NET 8)
#       -> API (/api) ve React arayüzü aynı adresten yayınlanır
#
#  Gereksinimler (macOS):  brew install azure-cli sqlcmd node
#                          .NET 8 SDK: https://dotnet.microsoft.com/download
#  Önce:                   az login
#
#  Kullanım (depo kök klasöründen):
#    ./azure/azure-deploy.sh               ilk kurulum veya kodu güncelleme
#    ./azure/azure-deploy.sh --reset-db    veritabanını örnek veriye sıfırla
#    ./azure/azure-deploy.sh --sil         tüm Azure kaynaklarını sil
#
#  Ayarlar (isteğe bağlı ortam değişkenleri):
#    LOCATION=westeurope   RG=sporsalonu-rg   EK=<isimlere eklenecek sonek>
#    SQL_YUKLEME=sqlcmd    (varsayılan) SQL scripti bu bilgisayardan sqlcmd ile yüklenir
#    SQL_YUKLEME=uygulama  1433 portu kapalıysa: script Azure'daki uygulama tarafından
#                          bir kereliğine çalıştırılır (sqlcmd gerekmez)
#
#  Oluşturulan isimler ve şifreler azure/.azure-deploy.env dosyasına
#  kaydedilir (git'e eklenmez). Script tekrar çalıştırıldığında aynı
#  kaynakları kullanır, yenilerini oluşturmaz.
# =====================================================================
set -euo pipefail

KOK="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
AYAR_DOSYASI="$KOK/azure/.azure-deploy.env"
GECICI="$(mktemp -d)"
trap 'rm -rf "$GECICI"' EXIT

yesil() { printf '\033[1;32m%s\033[0m\n' "$*"; }
sari()  { printf '\033[1;33m%s\033[0m\n' "$*"; }
kirmizi() { printf '\033[1;31m%s\033[0m\n' "$*" >&2; }
adim()  { printf '\n\033[1;36m▶ %s\033[0m\n' "$*"; }

RESET_DB=0
case "${1:-}" in
  --reset-db) RESET_DB=1 ;;
  --sil) SIL=1 ;;
  "") ;;
  *) kirmizi "Bilinmeyen parametre: $1"; exit 1 ;;
esac

# ------------------------------------------------------------- 0. Kontroller
adim "Gereksinimler kontrol ediliyor"
SQL_YUKLEME="${SQL_YUKLEME:-sqlcmd}"
araclar="az dotnet npm zip curl openssl"
[ "$SQL_YUKLEME" = sqlcmd ] && araclar="$araclar sqlcmd"
eksik=0
for arac in $araclar; do
  if ! command -v "$arac" >/dev/null 2>&1; then kirmizi "  eksik: $arac"; eksik=1; fi
done
if [ "$eksik" = 1 ]; then
  kirmizi "Eksik araçları kurun: brew install azure-cli sqlcmd node  (+ .NET 8 SDK)"
  exit 1
fi
if ! dotnet --list-sdks | grep -q '^8\.'; then
  kirmizi ".NET 8 SDK bulunamadı: https://dotnet.microsoft.com/download/dotnet/8.0"; exit 1
fi
if ! az account show >/dev/null 2>&1; then
  kirmizi "Azure'a giriş yapılmamış. Önce: az login"; exit 1
fi
yesil "  Abonelik: $(az account show --query name -o tsv)"

# ------------------------------------------------------------- 1. Ayarlar
if [ -f "$AYAR_DOSYASI" ]; then
  # shellcheck disable=SC1090
  source "$AYAR_DOSYASI"
  yesil "  Kayıtlı ayarlar kullanılıyor: $AYAR_DOSYASI"
else
  EK="${EK:-$(openssl rand -hex 3)}"
  RG="${RG:-sporsalonu-rg}"
  LOCATION="${LOCATION:-westeurope}"
  SQL_SUNUCU="sporsalonu-sql-$EK"
  SQL_DB="SporSalonuDB"
  SQL_KULLANICI="sporadmin"
  SQL_SIFRE="Sp$(openssl rand -hex 10)!aA9"
  PLAN="sporsalonu-plan"
  WEBAPP="sporsalonu-$EK"
  JWT_KEY="$(openssl rand -hex 32)"
  cat > "$AYAR_DOSYASI" <<EOF
RG="$RG"
LOCATION="$LOCATION"
SQL_SUNUCU="$SQL_SUNUCU"
SQL_DB="$SQL_DB"
SQL_KULLANICI="$SQL_KULLANICI"
SQL_SIFRE="$SQL_SIFRE"
PLAN="$PLAN"
WEBAPP="$WEBAPP"
JWT_KEY="$JWT_KEY"
EOF
  chmod 600 "$AYAR_DOSYASI"
  yesil "  Yeni ayarlar oluşturuldu: $AYAR_DOSYASI"
fi

if [ "${SIL:-0}" = 1 ]; then
  adim "Kaynak grubu siliniyor: $RG"
  read -r -p "  '$RG' içindeki TÜM kaynaklar silinecek. Emin misiniz? (evet/hayır) " cevap
  [ "$cevap" = "evet" ] || { sari "  İptal edildi."; exit 0; }
  az group delete -n "$RG" --yes --no-wait
  mv "$AYAR_DOSYASI" "$AYAR_DOSYASI.silindi"
  yesil "  Silme başlatıldı (birkaç dakika sürer)."
  exit 0
fi

# ------------------------------------------------------------- 2. Kaynak grubu
adim "Kaynak sağlayıcıları ve kaynak grubu ($RG, $LOCATION)"
az provider register --namespace Microsoft.Sql --wait >/dev/null
az provider register --namespace Microsoft.Web --wait >/dev/null
az group create -n "$RG" -l "$LOCATION" -o none

# ------------------------------------------------------------- 3. Azure SQL
adim "Azure SQL sunucusu: $SQL_SUNUCU"
if ! az sql server show -g "$RG" -n "$SQL_SUNUCU" -o none 2>/dev/null; then
  az sql server create -g "$RG" -n "$SQL_SUNUCU" -l "$LOCATION" \
    --admin-user "$SQL_KULLANICI" --admin-password "$SQL_SIFRE" -o none
fi

# Azure servisleri (App Service) ve bu bilgisayar veritabanına erişebilsin
az sql server firewall-rule create -g "$RG" -s "$SQL_SUNUCU" -n AzureServisleri \
  --start-ip-address 0.0.0.0 --end-ip-address 0.0.0.0 -o none
if [ "$SQL_YUKLEME" = sqlcmd ]; then
  BENIM_IP="$(curl -fsS https://api.ipify.org)"
  az sql server firewall-rule create -g "$RG" -s "$SQL_SUNUCU" -n KurulumBilgisayari \
    --start-ip-address "$BENIM_IP" --end-ip-address "$BENIM_IP" -o none
  yesil "  Güvenlik duvarı: Azure servisleri + $BENIM_IP"
else
  yesil "  Güvenlik duvarı: Azure servisleri"
fi

adim "Veritabanı: $SQL_DB (Turkish_CI_AS)"
DB_YENI=0
if ! az sql db show -g "$RG" -s "$SQL_SUNUCU" -n "$SQL_DB" -o none 2>/dev/null; then
  DB_YENI=1
  # Ücretsiz teklif: abonelik başına 1 serverless veritabanı, aylık limit dolunca duraklar (ücret çıkmaz)
  if az sql db create -g "$RG" -s "$SQL_SUNUCU" -n "$SQL_DB" \
       --edition GeneralPurpose --family Gen5 --capacity 2 --compute-model Serverless \
       --use-free-limit --free-limit-exhaustion-behavior AutoPause \
       --collation Turkish_CI_AS --backup-storage-redundancy Local -o none 2>"$GECICI/db.err"; then
    yesil "  Ücretsiz teklif (serverless) ile oluşturuldu."
  else
    sari "  Ücretsiz teklif kullanılamadı: $(tail -1 "$GECICI/db.err")"
    read -r -p "  Bunun yerine Basic katmanı (~5 USD/ay) kullanılsın mı? (evet/hayır) " cevap
    [ "$cevap" = "evet" ] || { kirmizi "  Kurulum durduruldu."; exit 1; }
    az sql db create -g "$RG" -s "$SQL_SUNUCU" -n "$SQL_DB" --service-objective Basic \
      --collation Turkish_CI_AS --backup-storage-redundancy Local -o none
  fi
fi

KURULUM_UYGULAMADA=0
if { [ "$DB_YENI" = 1 ] || [ "$RESET_DB" = 1 ]; } && [ "$SQL_YUKLEME" = uygulama ]; then
  KURULUM_UYGULAMADA=1
  sari "  SQL scripti yayından sonra Azure'daki uygulama tarafından yüklenecek."
elif [ "$DB_YENI" = 1 ] || [ "$RESET_DB" = 1 ]; then
  adim "Tablolar, trigger'lar, view'lar, prosedürler ve örnek veriler yükleniyor"
  # Azure SQL'de CREATE DATABASE / USE kullanılamaz: scriptin ilk bölümü çıkarılır
  sed '/^IF DB_ID(N.SporSalonuDB.) IS NULL/,/^USE SporSalonuDB;/d' \
    "$KOK/database/SporSalonuDB.sql" > "$GECICI/azure.sql"
  # Serverless veritabanı uyanırken ilk bağlantı zaman aşımına uğrayabilir: 3 deneme
  for deneme in 1 2 3; do
    if sqlcmd -S "tcp:$SQL_SUNUCU.database.windows.net,1433" -d "$SQL_DB" \
         -U "$SQL_KULLANICI" -P "$SQL_SIFRE" -i "$GECICI/azure.sql" -b > "$GECICI/sql.log" 2>&1; then
      grep -E "TEST|tamamlandı" "$GECICI/sql.log" | sed 's/^/  /'
      break
    fi
    if [ "$deneme" = 3 ]; then kirmizi "  SQL script çalıştırılamadı:"; tail -20 "$GECICI/sql.log" >&2; exit 1; fi
    sari "  Bağlantı denemesi $deneme başarısız, 20 sn sonra tekrar..."; sleep 20
  done
else
  sari "  Veritabanı zaten var, veriler korunuyor. (Sıfırlamak için: --reset-db)"
fi

# ------------------------------------------------------------- 4. App Service
adim "App Service planı (F1 ücretsiz, Linux) ve Web App: $WEBAPP"
if ! az appservice plan show -g "$RG" -n "$PLAN" -o none 2>/dev/null; then
  az appservice plan create -g "$RG" -n "$PLAN" -l "$LOCATION" --sku F1 --is-linux -o none
fi
if ! az webapp show -g "$RG" -n "$WEBAPP" -o none 2>/dev/null; then
  az webapp create -g "$RG" -p "$PLAN" -n "$WEBAPP" --runtime "DOTNETCORE:8.0" -o none
fi

BAGLANTI="Server=tcp:$SQL_SUNUCU.database.windows.net,1433;Database=$SQL_DB;User Id=$SQL_KULLANICI;Password=$SQL_SIFRE;Encrypt=True;TrustServerCertificate=False;Connection Timeout=60;"
az webapp config connection-string set -g "$RG" -n "$WEBAPP" -t SQLAzure \
  --settings "SporSalonuDB=$BAGLANTI" -o none
az webapp config appsettings set -g "$RG" -n "$WEBAPP" -o none --settings \
  "Jwt__Key=$JWT_KEY" "ASPNETCORE_ENVIRONMENT=Production" "TZ=Europe/Istanbul"
az webapp update -g "$RG" -n "$WEBAPP" --https-only true -o none

# ------------------------------------------------------------- 5. Derleme
adim "React arayüzü derleniyor"
( cd "$KOK/frontend" && npm ci --no-audit --no-fund --loglevel=error && VITE_API_URL=/api npm run build --silent )

adim ".NET API yayınlanıyor"
dotnet publish "$KOK/backend/SporSalonu.Api/SporSalonu.Api.csproj" -c Release -o "$GECICI/yayin" --nologo -v q
mkdir -p "$GECICI/yayin/wwwroot"
cp -R "$KOK/frontend/dist/." "$GECICI/yayin/wwwroot/"
if [ "$KURULUM_UYGULAMADA" = 1 ]; then
  mkdir -p "$GECICI/yayin/kurulum"
  cp "$KOK/database/SporSalonuDB.sql" "$GECICI/yayin/kurulum/"
  az webapp config appsettings set -g "$RG" -n "$WEBAPP" --settings VERITABANI_KUR=1 -o none
fi
( cd "$GECICI/yayin" && zip -qr "$GECICI/paket.zip" . )

adim "Azure'a yükleniyor (1-3 dakika)"
az webapp deploy -g "$RG" -n "$WEBAPP" --src-path "$GECICI/paket.zip" --type zip --async false -o none

ADRES="https://$WEBAPP.azurewebsites.net"

if [ "$KURULUM_UYGULAMADA" = 1 ]; then
  adim "Veritabanı uygulama içinden kuruluyor (SporSalonuDB.sql)"
  durum=""
  for _ in $(seq 1 60); do
    rapor="$(curl -s "$ADRES/api/kurulum/rapor" || true)"
    durum="$(printf '%s' "$rapor" | sed -n 's/^DURUM: //p')"
    { [ "$durum" = tamamlandi ] || [ "$durum" = hata ]; } && break
    sleep 10
  done
  printf '%s\n' "$rapor" | grep -E "TEST|tamamlandı|HATA|batch" | sed 's/^/  /' || true
  # Kurulum anahtarı kaldırılır; uygulama yeniden başlar ve /api/kurulum kapanır
  az webapp config appsettings delete -g "$RG" -n "$WEBAPP" --setting-names VERITABANI_KUR -o none
  [ "$durum" = tamamlandi ] || { kirmizi "  Veritabanı kurulumu tamamlanamadı (durum: ${durum:-yanıt yok})."; exit 1; }
fi

# ------------------------------------------------------------- 6. Kontrol
adim "Uygulama kontrol ediliyor: $ADRES"
for _ in $(seq 1 18); do
  kod="$(curl -s -o /dev/null -w '%{http_code}' "$ADRES/api/paketler" || true)"
  [ "$kod" = 200 ] && break
  sleep 10
done
if [ "$kod" = 200 ]; then
  yesil "  API veritabanından yanıt veriyor (HTTP 200)."
else
  sari "  API henüz yanıt vermedi (HTTP $kod). F1 planında ilk açılış birkaç dakika sürebilir;"
  sari "  loglar için: az webapp log tail -g $RG -n $WEBAPP"
fi

cat <<EOF

$(yesil "✔ Kurulum tamamlandı")
  Uygulama : $ADRES
  Swagger  : $ADRES/swagger
  Örnek giriş: admin@sporsalonu.com / Kuvvet#Hedef47   (Yönetici)

  SQL sunucusu : $SQL_SUNUCU.database.windows.net
  Veritabanı   : $SQL_DB   Kullanıcı: $SQL_KULLANICI
  Şifre ve diğer ayarlar: azure/.azure-deploy.env

  Kodu güncelledikten sonra aynı komutu tekrar çalıştırın.
  Tüm kaynakları silmek için: ./azure/azure-deploy.sh --sil
EOF
