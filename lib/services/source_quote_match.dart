/// Matches every quoted letter and digit, tolerating typography differences.
/// Offsets refer to the original text; explicitly omitted words are never marked.
List<(int, int)> sourceQuoteRanges(String text, String quote) {
  final letters = RegExp(r'[\p{L}\p{N}]', unicode: true);
  const ligatures = {
    'ﬁ': 'fi',
    'ﬂ': 'fl',
    'ﬀ': 'ff',
    'ﬃ': 'ffi',
    'ﬄ': 'ffl',
    'ß': 'ss',
  };
  (String, List<int>) normalize(String value) {
    final out = StringBuffer();
    final offsets = <int>[];
    for (var i = 0; i < value.length; i++) {
      final expanded =
          ligatures[value[i].toLowerCase()] ?? value[i].toLowerCase();
      for (var j = 0; j < expanded.length; j++) {
        if (letters.hasMatch(expanded[j])) {
          out.write(expanded[j]);
          offsets.add(i);
        }
      }
    }
    return (out.toString(), offsets);
  }

  final (haystack, offsets) = normalize(text);
  final parts = quote
      .split(RegExp(r'\.{3}|…'))
      .map((part) => normalize(part).$1)
      .where((part) => part.isNotEmpty)
      .toList();
  if (parts.isEmpty) return [];
  final match = RegExp(
    parts.map((p) => '(${RegExp.escape(p)})').join(r'.{0,2000}?'),
  ).firstMatch(haystack);
  if (match == null) return [];
  final ranges = <(int, int)>[];
  var cursor = match.start;
  for (final part in parts) {
    final start = haystack.indexOf(part, cursor);
    final end = start + part.length;
    ranges.add((offsets[start], offsets[end - 1] + 1));
    cursor = end;
  }
  return ranges;
}
