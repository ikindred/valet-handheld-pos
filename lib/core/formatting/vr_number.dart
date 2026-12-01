/// Normalizes a VR number for storage and duplicate lookup.
///
/// Digits only — letters, dashes, and other characters are stripped.
String normalizeVrNumber(String raw) =>
    raw.trim().replaceAll(RegExp(r'[^0-9]'), '');

/// Normalizes parking type for composite VR uniqueness lookup.
///
/// Empty / whitespace → `''` (treated as null parking type). Comparison is
/// case-insensitive via callers that upper-case before SQL.
String normalizeParkingTypeKey(String? raw) => (raw ?? '').trim().toUpperCase();

/// Value stored on the ticket row (null when blank).
String? normalizeParkingTypeForStorage(String? raw) {
  final t = (raw ?? '').trim();
  return t.isEmpty ? null : t;
}
