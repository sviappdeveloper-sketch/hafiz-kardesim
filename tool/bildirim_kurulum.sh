#!/bin/bash
# Bir kerelik kurulum (Google Cloud Shell'de): telefona anlık bildirim. Kart / Blaze planı GEREKMEZ.
#
# Bildirimleri ücretsiz Cloudflare sunucusu (cloudflare/bildirim) gönderir. Sunucunun Firestore'u
# okuyup FCM ile bildirim yollayabilmesi için burada "bildirim-worker" hizmet hesabı açılır. Bu
# hesabın anahtarını GitHub Actions her yayında kendisi oluşturur ve Cloudflare'e koyar; kimse elle
# anahtar taşımaz. Hatim Kardeşim'in ayarlarına dokunulmaz.
#
# Çalıştırma (Cloud Shell):
#   curl -sL https://raw.githubusercontent.com/sviappdeveloper-sketch/hafiz-kardesim/main/tool/bildirim_kurulum.sh | bash
set -e
P=hatim-kardesim
SA=bildirim-worker@$P.iam.gserviceaccount.com
GH=github-deploy@$P.iam.gserviceaccount.com
gcloud config set project $P >/dev/null

echo "== Gerekli API'ler (ücretsiz)"
gcloud services enable fcm.googleapis.com firestore.googleapis.com iam.googleapis.com

echo "== bildirim-worker hizmet hesabı"
gcloud iam service-accounts describe $SA >/dev/null 2>&1 || \
  gcloud iam service-accounts create bildirim-worker --display-name="Hafız Kardeşim bildirim sunucusu (Cloudflare)"
for R in roles/datastore.user roles/firebasecloudmessaging.admin; do
  gcloud projects add-iam-policy-binding $P --member=serviceAccount:$SA --role=$R --condition=None -q >/dev/null
  echo "rol: $R"
done

echo "== GitHub Actions'a izin: bu hesabın anahtarını yenileme + app/push yazma"
gcloud iam service-accounts add-iam-policy-binding $SA --member=serviceAccount:$GH --role=roles/iam.serviceAccountKeyAdmin -q >/dev/null
gcloud projects add-iam-policy-binding $P --member=serviceAccount:$GH --role=roles/datastore.user --condition=None -q >/dev/null

echo "== Anahtar oluşturma deneniyor (kurum kuralı engelliyor mu?)"
if gcloud iam service-accounts keys create /tmp/dene.json --iam-account $SA >/dev/null 2>&1; then
  K=$(python3 -c "import json;print(json.load(open('/tmp/dene.json'))['private_key_id'])")
  gcloud iam service-accounts keys delete "$K" --iam-account $SA -q >/dev/null; rm -f /tmp/dene.json
  echo "anahtar oluşturulabiliyor"
else
  echo "!! Anahtar oluşturulamadı (kurum kuralı: iam.disableServiceAccountKeyCreation). Claude'a haber ver."
  exit 1
fi
echo KURULUM_TAMAM
