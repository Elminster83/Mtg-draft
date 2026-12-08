import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import '../core/booster/card_pool.dart';
import '../core/models/mtg_card.dart';
import '../core/sets/set_definition.dart';
import 'cache/card_cache.dart';
import 'scryfall/scryfall_client.dart';

/// Punto unico per ottenere le carte di un set: prima la cache locale,
/// altrimenti Scryfall.
class CardRepository {
  CardRepository({required this.cache, ScryfallClient? client})
      : _client = client ?? ScryfallClient();

  final CardCache cache;
  final ScryfallClient _client;

  Future<bool> isDownloaded(SetDefinition set) => cache.has(set.code);

  /// Scarica (o ricarica) tutte le sorgenti del set e le salva in cache.
  Future<Map<String, List<MtgCard>>> download(SetDefinition set,
      {void Function(String message)? onProgress}) async {
    final result = <String, List<MtgCard>>{};
    for (final entry in set.sources.entries) {
      onProgress?.call('Scarico ${entry.key}...');
      result[entry.key] = await _client.search(entry.value);
    }
    if ((result['main'] ?? const []).isEmpty) {
      throw ScryfallException('Scryfall non ha restituito carte per ${set.name}');
    }
    await cache.save(set.code, result);
    return result;
  }

  /// Carica il set: dalla cache se presente, altrimenti lo scarica.
  Future<CardPool> loadPool(SetDefinition set,
      {void Function(String message)? onProgress}) async {
    final cached = await cache.load(set.code);
    final cards = cached ?? await download(set, onProgress: onProgress);
    return CardPool(set, cards);
  }

  /// Scarica in anticipo le immagini di tutte le carte apribili, per usare
  /// l'app offline. [onProgress] riceve (fatte, totali).
  Future<void> prefetchImages(CardPool pool,
      {void Function(int done, int total)? onProgress}) async {
    final urls = <String>{
      if (pool.definition.packImageUrl != null) pool.definition.packImageUrl!,
      for (final cards in pool.poolSizes.keys.map(pool.raw))
        for (final c in cards)
          if (c.imageNormal != null) c.imageNormal!,
    }.toList();
    var done = 0;
    for (final url in urls) {
      try {
        await DefaultCacheManager().getSingleFile(url);
      } catch (_) {
        // Un'immagine mancante non blocca le altre.
      }
      onProgress?.call(++done, urls.length);
    }
  }
}
