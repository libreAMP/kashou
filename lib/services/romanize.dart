const _consonants = {
  'क': 'k', 'ख': 'kh', 'ग': 'g', 'घ': 'gh', 'ङ': 'n', //
  'च': 'ch', 'छ': 'chh', 'ज': 'j', 'झ': 'jh', 'ञ': 'n',
  'ट': 't', 'ठ': 'th', 'ड': 'd', 'ढ': 'dh', 'ण': 'n',
  'त': 't', 'थ': 'th', 'द': 'd', 'ध': 'dh', 'न': 'n',
  'प': 'p', 'फ': 'ph', 'ब': 'b', 'भ': 'bh', 'म': 'm',
  'य': 'y', 'र': 'r', 'ल': 'l', 'ळ': 'l', 'व': 'v',
  'श': 'sh', 'ष': 'sh', 'स': 's', 'ह': 'h',
  '\u0958': 'q', '\u0959': 'kh', '\u095a': 'g', '\u095b': 'z',
  '\u095c': 'r', '\u095d': 'rh', '\u095e': 'f', '\u095f': 'y',
};
const _dotted = {
  'k': 'q', 'j': 'z', 'd': 'r', 'dh': 'rh', 'ph': 'f', 's': 'sh', //
};
const _vowels = {
  'अ': 'a', 'आ': 'a', 'इ': 'i', 'ई': 'i', 'उ': 'u', 'ऊ': 'u', //
  'ऋ': 'ri', 'ए': 'e', 'ऐ': 'ai', 'ओ': 'o', 'औ': 'au', 'ऑ': 'o', 'ऍ': 'e',
};
const _signs = {
  'ा': 'a', 'ि': 'i', 'ी': 'i', 'ु': 'u', 'ू': 'u', 'ृ': 'ri', //
  'े': 'e', 'ै': 'ai', 'ो': 'o', 'ौ': 'au', 'ॉ': 'o', 'ॅ': 'e',
};

final _word = RegExp('[\u0900-\u0963\u0971-\u097f\u0a01-\u0a75\u200c\u200d]+');
final _foreign = RegExp('[^\u0000-\u036f\u1e00-\u1eff\u2000-\u2bff]');

class _Unit {
  _Unit(this.consonant, this.vowel);

  String consonant;
  String vowel;
  bool open = false;
  String nasal = '';

  bool get bare => open && nasal.isEmpty;
}

String? romanize(String text, [String? given]) {
  if (!_foreign.hasMatch(text)) return null;
  if (given != null && given.trim().isNotEmpty) return given.trim();
  if (!_word.hasMatch(text)) return null;
  return text
      .replaceAllMapped(_word, (m) => _spell(m[0]!))
      .replaceAll('।', '.');
}

String _spell(String word) {
  final units = <_Unit>[];
  var twice = false;
  for (final rune in word.runes) {
    if (rune == 0x0a71) {
      twice = true;
      continue;
    }
    final char = String.fromCharCode(switch (rune) {
      0x0a70 => 0x0902,
      >= 0x0a01 && < 0x0a70 => rune - 0x100,
      _ => rune,
    });
    final last = units.lastOrNull;
    if (_consonants[char] case final c?) {
      units.add(_Unit(twice ? '${c[0]}$c' : c, 'a')..open = true);
      twice = false;
    } else if (_vowels[char] case final v?) {
      units.add(_Unit('', v));
    } else if (last == null) {
      continue;
    } else if (_signs[char] case final v?) {
      last
        ..vowel = v
        ..open = false;
    } else if (char == '्') {
      last
        ..vowel = ''
        ..open = false;
    } else if (char == '़') {
      last.consonant = _dotted[last.consonant] ?? last.consonant;
    } else if (char == 'ं' || char == 'ँ') {
      last.nasal = 'n';
    } else if (char == 'ः') {
      last.nasal = 'h';
    }
  }

  if (units.length > 1 && units.last.bare) units.last.vowel = '';
  for (var i = units.length - 2; i > 0; i--) {
    final next = units[i + 1];
    if (units[i].bare &&
        units[i - 1].vowel.isNotEmpty &&
        next.consonant.isNotEmpty &&
        next.vowel.isNotEmpty) {
      units[i].vowel = '';
    }
  }
  for (final (i, u) in units.indexed.skip(1)) {
    final before = units[i - 1];
    if (before.vowel.isNotEmpty) continue;
    if (u.consonant == 'v') u.consonant = 'w';
    if (u.consonant == 'chh' && before.consonant == 'ch') u.consonant = 'h';
  }
  return [for (final u in units) '${u.consonant}${u.vowel}${u.nasal}'].join();
}
