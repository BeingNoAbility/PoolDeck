final RegExp _alphaDriveFamilyRe = RegExp(r'^(xvd|sd|vd|hd)([a-z]+)(.*)$');
final RegExp _naturalTokenRe = RegExp(r'(\d+|\D+)');

/// Natural alphanumeric comparator for TrueNAS / Linux / FreeBSD disk device
/// names (`sda < sdb < ... < sdj < sdaa`, `nvme0n1 < nvme1n1 < nvme10n1`,
/// `da0 < da2 < da10`).
int compareDiskDeviceNames(String a, String b) {
  final la = a.trim().toLowerCase();
  final lb = b.trim().toLowerCase();

  final famA = _alphaDriveFamilyRe.firstMatch(la);
  final famB = _alphaDriveFamilyRe.firstMatch(lb);
  if (famA != null && famB != null && famA.group(1) == famB.group(1)) {
    final lettersA = famA.group(2)!;
    final lettersB = famB.group(2)!;
    final lenCmp = lettersA.length.compareTo(lettersB.length);
    if (lenCmp != 0) return lenCmp;
    final lexCmp = lettersA.compareTo(lettersB);
    if (lexCmp != 0) return lexCmp;
    final tailCmp = _compareNaturalSegments(famA.group(3)!, famB.group(3)!);
    if (tailCmp != 0) return tailCmp;
    return a.compareTo(b);
  }

  final natCmp = _compareNaturalSegments(la, lb);
  if (natCmp != 0) return natCmp;
  return a.compareTo(b);
}

int _compareNaturalSegments(String a, String b) {
  final tokensA = _naturalTokenRe.allMatches(a).map((m) => m.group(0)!).toList();
  final tokensB = _naturalTokenRe.allMatches(b).map((m) => m.group(0)!).toList();
  final minLen = tokensA.length < tokensB.length ? tokensA.length : tokensB.length;
  for (var i = 0; i < minLen; i++) {
    final ta = tokensA[i];
    final tb = tokensB[i];
    if (ta == tb) continue;
    final na = int.tryParse(ta);
    final nb = int.tryParse(tb);
    if (na != null && nb != null) {
      final numCmp = na.compareTo(nb);
      if (numCmp != 0) return numCmp;
      final lenCmp = ta.length.compareTo(tb.length);
      if (lenCmp != 0) return lenCmp;
    } else {
      final strCmp = ta.compareTo(tb);
      if (strCmp != 0) return strCmp;
    }
  }
  return tokensA.length.compareTo(tokensB.length);
}
