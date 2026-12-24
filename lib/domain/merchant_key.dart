/// The form of a merchant name used to match merchant rules. Pure Dart.
///
/// "SPICE COURT", "Spice Court" and "spice-court." all give "spicecourt".
/// UPI ids keep their handle: "Metro@YBL" gives "metro@ybl".
String merchantKey(String merchant) {
  final lower = merchant.toLowerCase().trim();
  if (lower.contains('@')) return lower.replaceAll(RegExp(r'\s+'), '');
  return lower.replaceAll(RegExp(r'[^a-z0-9]'), '');
}
