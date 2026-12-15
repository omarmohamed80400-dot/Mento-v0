import 'dart:convert';
import 'dart:typed_data';

/// A launchable app discovered by the native Android layer.
class InstalledApp {
  const InstalledApp({
    required this.name,
    required this.packageName,
    this.iconBase64,
  });

  final String name;
  final String packageName;
  final String? iconBase64;

  /// Decodes the native Base64 PNG once per access. Returns null when the
  /// platform did not supply an icon (or the payload is malformed).
  Uint8List? get iconBytes {
    final raw = iconBase64;
    if (raw == null || raw.isEmpty) return null;
    try {
      return base64Decode(raw);
    } catch (_) {
      return null;
    }
  }

  factory InstalledApp.fromMap(Map<dynamic, dynamic> map) {
    return InstalledApp(
      name: (map['name'] as String?)?.trim().isNotEmpty == true
          ? (map['name'] as String).trim()
          : ((map['packageName'] as String?) ?? ''),
      packageName: (map['packageName'] as String?) ?? '',
      iconBase64: map['icon'] as String?,
    );
  }
}
