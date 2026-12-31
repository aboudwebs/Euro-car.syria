import 'package:flutter/material.dart' hide Text;

import '../widgets/pickers.dart';
import 'api_client.dart';

const String defaultSupportWhatsappMessage = 'أريد التواصل مع دعم اليورو';
const String defaultSalesWhatsappMessage = 'أريد التواصل مع قسم المبيعات في اليورو';

/// WhatsApp contacts fetched from GET /api/support/config.
class SupportContactConfig {
  const SupportContactConfig({
    required this.whatsappPhone,
    required this.salesWhatsappPhone,
    required this.message,
  });

  factory SupportContactConfig.fromJson(Map<String, dynamic> json) {
    final String rawPhone = json['whatsappPhone']?.toString() ?? '';
    final String rawSalesPhone = json['salesWhatsappPhone']?.toString() ?? '';
    final String rawMessage = json['message']?.toString().trim() ?? '';
    return SupportContactConfig(
      whatsappPhone: rawPhone,
      salesWhatsappPhone: rawSalesPhone,
      message: rawMessage.isNotEmpty ? rawMessage : defaultSupportWhatsappMessage,
    );
  }

  final String whatsappPhone;
  final String salesWhatsappPhone;
  final String message;

  String get normalizedPhone => whatsappPhone.replaceAll(RegExp(r'[^0-9]'), '');
  String get normalizedSalesPhone => salesWhatsappPhone.replaceAll(RegExp(r'[^0-9]'), '');

  bool get hasValidPhone => normalizedPhone.length >= 8;
  bool get hasValidSalesPhone => normalizedSalesPhone.length >= 8;

  Uri? buildWhatsAppUri({String? customMessage}) {
    final String phone = normalizedPhone;
    if (phone.length < 8) return null;
    final String body = (customMessage != null && customMessage.trim().isNotEmpty)
        ? customMessage.trim()
        : message;
    return Uri.parse('https://wa.me/$phone?text=${Uri.encodeComponent(body)}');
  }

  Uri? buildSalesWhatsAppUri({String? customMessage}) {
    final String phone = normalizedSalesPhone;
    if (phone.length < 8) return null;
    final String body = (customMessage != null && customMessage.trim().isNotEmpty)
        ? customMessage.trim()
        : defaultSalesWhatsappMessage;
    return Uri.parse('https://wa.me/$phone?text=${Uri.encodeComponent(body)}');
  }
}

/// Fetches public WhatsApp contact configuration from the server without authentication.
Future<SupportContactConfig> fetchSupportContactConfig(ApiClient api) async {
  final Map<String, dynamic> data = await api.getJson('/api/support/config', auth: false);
  return SupportContactConfig.fromJson(data);
}

/// Opens the configured WhatsApp support link.
Future<bool> openSupportWhatsApp(
  BuildContext context, {
  required ApiClient api,
  SupportContactConfig? config,
  String? customMessage,
  String unavailableMessage = 'التواصل عبر واتساب غير متاح حالياً.',
}) async {
  SupportContactConfig? resolved = config;
  if (resolved == null || !resolved.hasValidPhone) {
    try {
      resolved = await fetchSupportContactConfig(api);
    } catch (_) {
      if (context.mounted) showSnack(context, 'تعذر جلب رقم الدعم الفني من الخادم. حاول مجدداً.');
      return false;
    }
  }
  final Uri? uri = resolved.buildWhatsAppUri(customMessage: customMessage);
  if (uri == null) {
    if (context.mounted) showSnack(context, unavailableMessage);
    return false;
  }
  final bool opened = await openExternalUrl(uri.toString());
  if (!opened && context.mounted) showSnack(context, 'تعذر فتح واتساب.');
  return opened;
}

/// Opens the configured sales WhatsApp link. The phone number is never exposed in the UI.
Future<bool> openSalesWhatsApp(
  BuildContext context, {
  required ApiClient api,
  String? customMessage,
}) async {
  SupportContactConfig resolved;
  try {
    resolved = await fetchSupportContactConfig(api);
  } catch (_) {
    if (context.mounted) showSnack(context, 'تعذر جلب رقم قسم المبيعات من الخادم. حاول مجدداً.');
    return false;
  }
  final Uri? uri = resolved.buildSalesWhatsAppUri(customMessage: customMessage);
  if (uri == null) {
    if (context.mounted) showSnack(context, 'التواصل مع قسم المبيعات غير متاح حالياً.');
    return false;
  }
  final bool opened = await openExternalUrl(uri.toString());
  if (!opened && context.mounted) showSnack(context, 'تعذر فتح واتساب.');
  return opened;
}
