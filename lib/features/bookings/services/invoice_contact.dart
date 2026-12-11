/// Picks the first real contact email for printed documents (invoices,
/// confirmations). Internal placeholders such as `social_<id>@boutiflow.local`
/// or `hotel@example.com` are never printed; an empty string means "no email".
String invoiceContactEmail(Iterable<String?> candidates) {
  for (final candidate in candidates) {
    final email = candidate?.trim() ?? '';
    if (isRealContactEmail(email)) return email;
  }
  return '';
}

bool isRealContactEmail(String email) {
  final value = email.trim().toLowerCase();
  if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value)) return false;
  final domain = value.split('@').last;
  const placeholderDomains = {
    'boutiflow.local',
    'example.com',
    'example.org',
    'example.net',
    'privaterelay.appleid.com',
  };
  if (placeholderDomains.contains(domain)) return false;
  if (domain.endsWith('.local') || domain.endsWith('.invalid')) return false;
  if (value.startsWith('social_')) return false;
  return true;
}
