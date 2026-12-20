import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;

/// Store-specific wording for the Android (Google Play) build.
///
/// The base strings in [AppLocalizations] describe the App Store (iTunes
/// account, Apple ID settings). On Android those keys are swapped for the
/// Google Play equivalents below so the paywall and account deletion texts
/// point users to the right place to manage or cancel a subscription.
bool get usesGooglePlayStoreText => !kIsWeb && Platform.isAndroid;

const _googlePlayText = <String, Map<String, String>>{
  'en': {
    'paywallLifetimeSubInfo':
        'This is a one-time purchase. Payment will be charged to your Google Play account at confirmation of purchase. There are no recurring fees or automatic renewals.',
    'paywallSubInfoBody':
        'Payment will be charged to your Google Play account at confirmation of purchase. The subscription renews automatically unless you cancel it before the end of the current period. You can manage or cancel your subscription anytime in Google Play > Payments & subscriptions > Subscriptions.',
    'paywallCancelAnytime': '🔒 No commitment • Cancel anytime in Google Play',
    'paywallTrialSubInfo':
        'Your subscription includes a {days}-day free trial. If you do not cancel before the trial ends, your Google Play account will be charged {price} for {period}. You can manage or cancel your subscription anytime in Google Play > Payments & subscriptions > Subscriptions.',
    'secDeleteAccountStoreNote':
        'Deleting your account does NOT cancel a Google Play subscription. Cancel it in Google Play > Payments & subscriptions > Subscriptions to avoid further charges.',
    'rateAppOnStore': 'Rate BoutiFlow on Google Play',
  },
  'tr': {
    'paywallLifetimeSubInfo':
        'Bu tek seferlik bir satın almadır. Ödeme, satın alma onayında Google Play hesabınızdan tahsil edilir. Yinelenen ücret veya otomatik yenileme yoktur.',
    'paywallSubInfoBody':
        'Ödeme, satın alma onayında Google Play hesabınızdan tahsil edilir. Abonelik, mevcut dönem bitmeden iptal edilmediği sürece otomatik olarak yenilenir. Aboneliğinizi istediğiniz zaman Google Play > Ödemeler ve abonelikler > Abonelikler bölümünden yönetebilir veya iptal edebilirsiniz.',
    'paywallCancelAnytime':
        '🔒 Taahhüt yok • Google Play\'den istediğin zaman iptal et',
    'paywallTrialSubInfo':
        'Aboneliğiniz {days} günlük ücretsiz deneme süresi içerir. Deneme süresi bitmeden iptal etmezseniz, {period} için {price} tutarı Google Play hesabınızdan tahsil edilir. Aboneliğinizi istediğiniz zaman Google Play > Ödemeler ve abonelikler > Abonelikler bölümünden yönetebilir veya iptal edebilirsiniz.',
    'secDeleteAccountStoreNote':
        'Hesabınızı silmek Google Play aboneliğinizi İPTAL ETMEZ. Ek ücret ödememek için aboneliği Google Play > Ödemeler ve abonelikler > Abonelikler bölümünden iptal edin.',
    'rateAppOnStore': 'Bizi Google Play\'de Değerlendirin',
  },
  'de': {
    'paywallLifetimeSubInfo':
        'Dies ist ein einmaliger Kauf. Die Zahlung wird bei der Kaufbestätigung von Ihrem Google-Play-Konto abgebucht. Es gibt keine wiederkehrenden Gebühren oder automatischen Verlängerungen.',
    'paywallSubInfoBody':
        'Die Zahlung wird bei der Kaufbestätigung von Ihrem Google-Play-Konto abgebucht. Das Abonnement verlängert sich automatisch, sofern Sie es nicht vor Ende des aktuellen Zeitraums kündigen. Sie können Ihr Abonnement jederzeit in Google Play unter Zahlungen und Abos > Abos verwalten oder kündigen.',
    'paywallCancelAnytime':
        '🔒 Keine Bindung • Jederzeit in Google Play kündbar',
    'paywallTrialSubInfo':
        'Ihr Abonnement beinhaltet eine {days}-tägige kostenlose Testversion. Wenn Sie nicht vor Ablauf des Testzeitraums kündigen, wird Ihr Google-Play-Konto mit {price} für {period} belastet. Sie können Ihr Abonnement jederzeit in Google Play unter Zahlungen und Abos > Abos verwalten oder kündigen.',
    'secDeleteAccountStoreNote':
        'Das Löschen des Kontos kündigt KEIN Google-Play-Abo. Kündige es in Google Play unter Zahlungen und Abos > Abos, um weitere Kosten zu vermeiden.',
    'rateAppOnStore': 'BoutiFlow bei Google Play bewerten',
  },
  'ru': {
    'paywallLifetimeSubInfo':
        'Это разовая покупка. Оплата будет списана с вашего аккаунта Google Play при подтверждении покупки. Никаких повторяющихся списаний или автоматических продлений.',
    'paywallSubInfoBody':
        'Оплата будет списана с вашего аккаунта Google Play при подтверждении покупки. Подписка продлевается автоматически, если вы не отмените её до окончания текущего периода. Управлять подпиской или отменить её можно в любое время в Google Play > Платежи и подписки > Подписки.',
    'paywallCancelAnytime':
        '🔒 Без обязательств • Отмена в Google Play в любое время',
    'paywallTrialSubInfo':
        'Ваша подписка включает {days}-дневный бесплатный пробный период. Если вы не отмените подписку до окончания пробного периода, с вашего аккаунта Google Play будет списано {price} за {period}. Управлять подпиской или отменить её можно в любое время в Google Play > Платежи и подписки > Подписки.',
    'secDeleteAccountStoreNote':
        'Удаление аккаунта НЕ отменяет подписку Google Play. Отмените её в Google Play > Платежи и подписки > Подписки, чтобы избежать дальнейших списаний.',
    'rateAppOnStore': 'Оценить BoutiFlow в Google Play',
  },
  'fr': {
    'paywallLifetimeSubInfo':
        'Il s\'agit d\'un achat unique. Le paiement sera débité de votre compte Google Play à la confirmation de l\'achat. Il n\'y a pas de frais récurrents ni de renouvellement automatique.',
    'paywallSubInfoBody':
        'Le paiement sera débité de votre compte Google Play à la confirmation de l\'achat. L\'abonnement se renouvelle automatiquement, sauf si vous le résiliez avant la fin de la période en cours. Vous pouvez gérer ou résilier votre abonnement à tout moment dans Google Play > Paiements et abonnements > Abonnements.',
    'paywallCancelAnytime':
        '🔒 Sans engagement • Annulez à tout moment sur Google Play',
    'paywallTrialSubInfo':
        'Votre abonnement comprend un essai gratuit de {days} jours. Si vous n’annulez pas avant la fin de la période d’essai, votre compte Google Play sera débité de {price} pour {period}. Vous pouvez gérer ou annuler votre abonnement à tout moment dans Google Play > Paiements et abonnements > Abonnements.',
    'secDeleteAccountStoreNote':
        'La suppression du compte n\'annule PAS un abonnement Google Play. Annulez-le dans Google Play > Paiements et abonnements > Abonnements pour éviter d\'autres frais.',
    'rateAppOnStore': 'Évaluer BoutiFlow sur Google Play',
  },
  'es': {
    'paywallLifetimeSubInfo':
        'Esta es una compra única. El pago se cargará a su cuenta de Google Play al confirmar la compra. No hay tarifas recurrentes ni renovaciones automáticas.',
    'paywallSubInfoBody':
        'El pago se cargará a su cuenta de Google Play al confirmar la compra. La suscripción se renueva automáticamente a menos que la cancele antes del final del período actual. Puede administrar o cancelar su suscripción en cualquier momento en Google Play > Pagos y suscripciones > Suscripciones.',
    'paywallCancelAnytime':
        '🔒 Sin compromiso • Cancela cuando quieras en Google Play',
    'paywallTrialSubInfo':
        'Tu suscripción incluye una prueba gratuita de {days} días. Si no cancelas antes de que finalice el período de prueba, se cobrará {price} por {period} a tu cuenta de Google Play. Puedes gestionar o cancelar tu suscripción en cualquier momento en Google Play > Pagos y suscripciones > Suscripciones.',
    'secDeleteAccountStoreNote':
        'Eliminar la cuenta NO cancela una suscripción de Google Play. Cancélala en Google Play > Pagos y suscripciones > Suscripciones para evitar más cargos.',
    'rateAppOnStore': 'Calificar BoutiFlow en Google Play',
  },
  'uk': {
    'paywallLifetimeSubInfo':
        'Це одноразова покупка. Оплату буде стягнуто з вашого облікового запису Google Play після підтвердження покупки. Жодних регулярних платежів чи автоматичних поновлень.',
    'paywallSubInfoBody':
        'Оплату буде стягнуто з вашого облікового запису Google Play після підтвердження покупки. Підписка поновлюється автоматично, якщо ви не скасуєте її до кінця поточного періоду. Керувати підпискою або скасувати її можна будь-коли в Google Play > Платежі й підписки > Підписки.',
    'paywallCancelAnytime':
        '🔒 Без зобов’язань • Скасування будь-коли в Google Play',
    'paywallTrialSubInfo':
        'Ваша підписка містить безкоштовний пробний період ({days} дн.). Якщо не скасувати її до завершення пробного періоду, з вашого облікового запису Google Play буде стягнуто {price} {period}. Керувати підпискою або скасувати її можна будь-коли в Google Play > Платежі й підписки > Підписки.',
    'secDeleteAccountStoreNote':
        'Видалення облікового запису НЕ скасовує підписку в Google Play. Скасуйте її в Google Play > Платежі й підписки > Підписки, щоб із вас більше не стягували кошти.',
    'rateAppOnStore': 'Оцінити BoutiFlow в Google Play',
  },
};

String? _googlePlayValue(String languageCode, String key) =>
    _googlePlayText[languageCode]?[key] ?? _googlePlayText['en']![key];

/// Returns the Google Play wording for [key], or null when the base string
/// should be used as is. [base] is the App Store text already resolved for
/// [languageCode].
String? googlePlayStoreText(String languageCode, String key, String base) {
  if (key == 'secDeleteAccountBody') {
    final note = _googlePlayValue(languageCode, 'secDeleteAccountStoreNote');
    final split = base.lastIndexOf('\n\n');
    if (note == null || split < 0) return null;
    return '${base.substring(0, split)}\n\n$note';
  }
  return _googlePlayValue(languageCode, key);
}

/// Title of the "rate us" settings row on Android, or null on iOS.
String? googlePlayRateTitle(String languageCode) => usesGooglePlayStoreText
    ? _googlePlayValue(languageCode, 'rateAppOnStore')
    : null;
