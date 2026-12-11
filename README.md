# BoutiFlow

Flutter tabanlı, çevrimdışı öncelikli konaklama ve tesis yönetimi uygulaması.

## RevenueCat

iOS sürümü RevenueCat'in App Store'a özel public SDK anahtarını kullanır.
Anahtar kodda varsayılan olarak tanımlıdır ve release build sırasında
`--dart-define` ile değiştirilebilir.

```bash
flutter run \
  --dart-define=REVENUECAT_APPLE_API_KEY=appl_YOUR_PUBLIC_SDK_KEY \
  --dart-define=REVENUECAT_ENTITLEMENT_ID="Boutiflow Premium"
```

```bash
flutter build ipa --release \
  --dart-define=REVENUECAT_APPLE_API_KEY=appl_YOUR_PUBLIC_SDK_KEY \
  --dart-define=REVENUECAT_ENTITLEMENT_ID="Boutiflow Premium"
```

Release build'de RevenueCat Test Store anahtarı kullanılmamalıdır. RevenueCat
offering içinde `boutiflow_premium_monthly` ve
`boutiflow_premium_yearly` ürünleri bulunmalıdır.

## AdMob

Debug/Profile derlemeleri Google test reklam kimliklerini, release derlemesi
gerçek iOS reklam kimliklerini kullanır. Uygulama UMP izin durumunu günceller,
gerekli formu gösterir ve yalnızca `canRequestAds()` olumluysa reklam SDK'sını
başlatır.

Yayın öncesinde AdMob > Privacy & messaging bölümünde iOS uygulaması için
European regulations mesajı ve gerekiyorsa IDFA açıklama mesajı yayınlanmalıdır.

## iOS Release

```bash
flutter analyze
flutter test
flutter build ipa --release
```

App Store Connect'e yüklemeden önce bundle ID, sürüm/build numarası, imzalama,
abonelik ürünleri, gizlilik beyanları, destek URL'si ve gizlilik politikası URL'si
kontrol edilmelidir.
