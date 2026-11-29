#!/bin/bash
# Bir kerelik kurulum (Google Cloud Shell'de çalıştırılır): telefona anlık bildirim (Cloud Functions +
# Firebase Cloud Messaging). GitHub Actions'ın "github-deploy" hesabına işlev yayınlama izni verilir.
#
# Önce Firebase konsolunda proje Blaze (kullandıkça öde) planına geçirilmeli; Cloud Functions bunu ister.
# Bu uygulamanın kullanımı ücretsiz kotanın (ayda 2 milyon çağrı) çok altında kalır. Güvenlik için
# aşağıda 1 dolarlık bütçe uyarısı da kurulur.
#
# Çalıştırma: Cloud Shell'de
#   curl -sL https://raw.githubusercontent.com/sviappdeveloper-sketch/hafiz-kardesim/main/tool/bildirim_kurulum.sh | bash
set -e
P=hatim-kardesim
N=668036405824
SA=github-deploy@$P.iam.gserviceaccount.com
gcloud config set project $P >/dev/null

echo "== Faturalandırma (Blaze) kontrolü"
if ! gcloud billing projects describe $P --format='value(billingEnabled)' 2>/dev/null | grep -qi true; then
  echo "!! Projede faturalandırma kapalı. Firebase konsolu › hatim-kardesim › sol altta 'Spark' › Blaze'e geç,"
  echo "   sonra bu komutu yeniden çalıştır."
  exit 1
fi

echo "== Gerekli API'ler"
gcloud services enable cloudfunctions.googleapis.com cloudbuild.googleapis.com artifactregistry.googleapis.com \
  run.googleapis.com eventarc.googleapis.com pubsub.googleapis.com fcm.googleapis.com firestore.googleapis.com \
  firebaseextensions.googleapis.com cloudbilling.googleapis.com

echo "== github-deploy hesabına işlev yayınlama izinleri"
for R in roles/cloudfunctions.admin roles/run.admin roles/eventarc.admin roles/artifactregistry.admin \
         roles/iam.serviceAccountUser roles/cloudbuild.builds.editor roles/pubsub.editor \
         roles/datastore.user roles/datastore.viewer roles/firebaseextensions.viewer roles/serviceusage.serviceUsageConsumer; do
  gcloud projects add-iam-policy-binding $P --member=serviceAccount:$SA --role=$R --condition=None -q >/dev/null
  echo "rol verildi: $R"
done

echo "== Firestore tetikleyicileri için Google hizmet hesapları"
# (Firebase aracı bunları kendisi vermeye çalışır ama github-deploy hesabının proje izni yok.)
gcloud beta services identity create --service=eventarc.googleapis.com >/dev/null 2>&1 || true
gcloud beta services identity create --service=pubsub.googleapis.com >/dev/null 2>&1 || true
COMPUTE=$N-compute@developer.gserviceaccount.com
gcloud projects add-iam-policy-binding $P --member=serviceAccount:service-$N@gcp-sa-pubsub.iam.gserviceaccount.com \
  --role=roles/iam.serviceAccountTokenCreator --condition=None -q >/dev/null
for R in roles/eventarc.eventReceiver roles/run.invoker roles/cloudbuild.builds.builder roles/artifactregistry.writer roles/logging.logWriter; do
  gcloud projects add-iam-policy-binding $P --member=serviceAccount:$COMPUTE --role=$R --condition=None -q >/dev/null
  echo "işlem hesabına rol: $R"
done

echo "== 1 dolarlık bütçe uyarısı (aşılırsa e-posta gelir)"
B=$(gcloud billing projects describe $P --format='value(billingAccountName)' | sed 's#billingAccounts/##')
if [ -n "$B" ] && ! gcloud billing budgets list --billing-account=$B --format='value(displayName)' 2>/dev/null | grep -q "hafiz-bildirim"; then
  gcloud billing budgets create --billing-account=$B --display-name=hafiz-bildirim --budget-amount=1USD \
    --threshold-rule=percent=0.5 --threshold-rule=percent=1.0 >/dev/null && echo "bütçe uyarısı kuruldu" || echo "bütçe uyarısı kurulamadı (elle kurulabilir)"
fi
echo KURULUM_TAMAM
