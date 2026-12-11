import 'package:url_launcher/url_launcher.dart';

/// WhatsApp integration service for sending messages
class WhatsAppService {
  /// Normalize phone number for WhatsApp wa.me links
  static String normalizePhoneForWhatsApp(String phone) {
    var cleanPhone = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (cleanPhone.startsWith('0')) {
      cleanPhone = cleanPhone.substring(1);
    }
    if (cleanPhone.length == 10) {
      cleanPhone = '90$cleanPhone';
    }
    return cleanPhone;
  }

  /// Generate WhatsApp deep link URL
  static String generateWhatsAppUrl(String phoneNumber, String message) {
    final phone = normalizePhoneForWhatsApp(phoneNumber);
    final encodedMessage = Uri.encodeComponent(message);
    return 'https://wa.me/$phone?text=$encodedMessage';
  }

  /// Generate WhatsApp share deep link without phone number
  static String generateWhatsAppShareUrl(String message) {
    final encodedMessage = Uri.encodeComponent(message);
    return 'https://wa.me/?text=$encodedMessage';
  }

  /// Open WhatsApp with pre-filled message
  static Future<bool> sendMessage(String phoneNumber, String message) async {
    final url = generateWhatsAppUrl(phoneNumber, message);
    final uri = Uri.parse(url);
    
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
      return true;
    }
    return false;
  }

  /// Open WhatsApp chat without pre-filled message
  static Future<bool> openChat(String phoneNumber) async {
    final cleanPhone = phoneNumber.replaceAll(RegExp(r'[^0-9+]'), '');
    final phone = cleanPhone.startsWith('+') ? cleanPhone.substring(1) : cleanPhone;
    
    final uri = Uri.parse('https://wa.me/$phone');
    
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
      return true;
    }
    return false;
  }

  /// Check if phone number is valid for WhatsApp (basic validation)
  static bool isValidPhone(String? phone) {
    if (phone == null || phone.isEmpty) return false;
    final cleanPhone = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    return cleanPhone.length >= 10;
  }
}
