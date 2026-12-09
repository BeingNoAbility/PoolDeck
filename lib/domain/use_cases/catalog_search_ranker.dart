/// Searchable application descriptor used by [CatalogSearchRanker].
class CatalogSearchCandidate<T> {
  const CatalogSearchCandidate({
    required this.payload,
    required this.identifier,
    required this.title,
    required this.subtitle,
    required this.category,
    required this.isOfficial,
    this.localizedCategory = '',
  });

  final T payload;
  final String identifier;
  final String title;
  final String subtitle;
  final String category;
  final String localizedCategory;
  final bool isOfficial;
}

/// Deterministic relevance-ranking search engine for PoolDeck's App Marketplace
/// (570+ TrueNAS Official Catalog apps + subscribed community stores).
///
/// Scoring tiers (highest wins):
/// - Exact identifier or title match: `1000`
/// - Identifier or title starts with query: `500`
/// - Word-boundary match in identifier/title: `350`
/// - Substring match in identifier/title: `220`
/// - Category (raw or localized) match: `90`
/// - Description/tagline match: `20`
/// - Tie-breakers: Official TrueNAS apps slightly ahead (`+10`), shorter title,
///   then alphabetical order.
class CatalogSearchRanker {
  const CatalogSearchRanker();

  static int score<T>(CatalogSearchCandidate<T> item, String rawQuery) {
    final q = rawQuery.trim().toLowerCase();
    if (q.isEmpty) return item.isOfficial ? 10 : 0;

    final id = item.identifier.trim().toLowerCase();
    final title = item.title.trim().toLowerCase();
    final cat = item.category.trim().toLowerCase();
    final locCat = item.localizedCategory.trim().toLowerCase();
    final sub = item.subtitle.trim().toLowerCase();

    var best = 0;

    if (id == q || title == q) {
      best = 1000;
    } else if (id.startsWith(q) || title.startsWith(q)) {
      best = 500;
    } else if (_matchesWordBoundary(id, q) || _matchesWordBoundary(title, q)) {
      best = 350;
    } else if (id.contains(q) || title.contains(q)) {
      best = 220;
    } else if (cat == q || locCat == q || cat.contains(q) || locCat.contains(q)) {
      best = 90;
    } else if (sub.contains(q)) {
      best = 20;
    } else {
      // Multi-token AND fallback (e.g. "photo backup" or "bt download")
      final tokens = q.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
      if (tokens.length > 1) {
        final combined = '$id $title $cat $locCat $sub';
        if (tokens.every(combined.contains)) {
          best = 60;
        }
      }
    }

    if (best == 0) return 0;
    return best + (item.isOfficial ? 10 : 0);
  }

  static bool _matchesWordBoundary(String haystack, String needle) {
    if (haystack.isEmpty || needle.isEmpty) return false;
    final words = haystack.split(RegExp(r'[^a-z0-9\u4e00-\u9fff]+'));
    return words.any((w) => w == needle || w.startsWith(needle));
  }

  /// Filters and sorts [candidates] by descending relevance score.
  static List<T> rank<T>(
    Iterable<CatalogSearchCandidate<T>> candidates,
    String rawQuery,
  ) {
    final q = rawQuery.trim().toLowerCase();
    if (q.isEmpty) {
      return candidates.map((c) => c.payload).toList(growable: false);
    }

    final scored = <({CatalogSearchCandidate<T> item, int score})>[];
    for (final c in candidates) {
      final s = score(c, q);
      if (s > 0) {
        scored.add((item: c, score: s));
      }
    }

    scored.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      final byLen = a.item.title.length.compareTo(b.item.title.length);
      if (byLen != 0) return byLen;
      return a.item.title.toLowerCase().compareTo(b.item.title.toLowerCase());
    });

    return scored.map((e) => e.item.payload).toList(growable: false);
  }
}
