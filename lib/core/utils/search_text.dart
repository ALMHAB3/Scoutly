/// Lower case, with the Arabic letters people type interchangeably unified
/// (أ/ا, ة/ه, ى/ي) and vowel marks removed.
String normalizeSearch(String text) => text
    .trim()
    .toLowerCase()
    .replaceAll(RegExp('[\u064B-\u0652\u0640]'), '')
    .replaceAll(RegExp('[أإآ]'), 'ا')
    .replaceAll('ة', 'ه')
    .replaceAll('ى', 'ي')
    .replaceAll(RegExp(r'\s+'), ' ');
