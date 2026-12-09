import 'dart:convert';
import 'dart:io';

import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import '../core/booster/card_pool.dart';
import '../core/models/mtg_card.dart';
import '../core/sets/generic_set.dart';
import '../core/sets/set_definition.dart';
import '../core/sets/set_registry.dart';
import '../core/sets/mtgjson_recipe.dart';
import 'cache/card_cache.dart';
import 'mtgjson/mtgjson_client.dart';
import 'scryfall/scryfall_client.dart';

/// Punto unico per ottenere le carte di un set: prima la cache locale,
/// altrimenti Scryfall.
class CardRepository {
  CardRepository({required this.cache, ScryfallClient? client, MtgjsonClient? mtgjson})
      : _client = client ?? ScryfallClient(),
        _mtgjson = mtgjson ?? MtgjsonClient();

  final CardCache cache;
  final ScryfallClient _client;
  final MtgjsonClient _mtgjson;

  List<ScryfallSetInfo>? _catalog;

  File get _catalogFile => File('${cache.directory.path}/scryfall_sets.json');

  /// Tutte le espansioni di Magic (da Scryfall), dalla piu' recente.
  /// L'elenco si salva sul telefono e si aggiorna al massimo una volta al
  /// giorno; senza internet si usa quello salvato.
  Future<List<ScryfallSetInfo>> catalog({bool refresh = false}) async {
    if (_catalog != null && !refresh) return _catalog!;
    final file = _catalogFile;
    List<ScryfallSetInfo>? saved;
    if (await file.exists()) {
      try {
        saved = [
          for (final s in jsonDecode(await file.readAsString()) as List)
            ScryfallSetInfo.fromJson(s as Map<String, dynamic>),
        ];
      } catch (_) {
        saved = null;
      }
    }
    final fresh = saved != null &&
        !refresh &&
        DateTime.now().difference(await file.lastModified()) < const Duration(days: 1);
    if (!fresh) {
      try {
        final list = await _client.sets();
        await cache.directory.create(recursive: true);
        await file.writeAsString(jsonEncode([for (final s in list) s.toJson()]));
        saved = list;
      } catch (e) {
        if (saved == null) rethrow;
      }
    }
    saved.sort((a, b) => b.releasedAt.compareTo(a.releasedAt));
    return _catalog = saved;
  }

  Map<String, String>? _packImages;

  File get _packImagesFile => File('${cache.directory.path}/pack_images.json');

  /// Foto delle bustine di tutti i set (codice -> indirizzo), da MTGJSON.
  /// Si salva sul telefono e si aggiorna una volta alla settimana; se non si
  /// riesce a scaricare si usa quella salvata (o nessuna foto).
  Future<Map<String, String>> packImages() async {
    if (_packImages != null) return _packImages!;
    final file = _packImagesFile;
    Map<String, String>? saved;
    if (await file.exists()) {
      try {
        saved = Map<String, String>.from(jsonDecode(await file.readAsString()) as Map);
      } catch (_) {
        saved = null;
      }
    }
    final fresh = saved != null &&
        DateTime.now().difference(await file.lastModified()) < const Duration(days: 7);
    if (!fresh) {
      try {
        final products = await _mtgjson.packProducts();
        saved = {for (final e in products.entries) e.key: MtgjsonRecipe.packImageUrl(e.value)};
        await cache.directory.create(recursive: true);
        await file.writeAsString(jsonEncode(saved));
      } catch (_) {
        // Senza rete: foto salvate o bustine disegnate.
      }
    }
    return _packImages = saved ?? const {};
  }

  /// Il set con la bustina standard (e la foto della bustina, se c'e').
  Future<SetDefinition> genericSet(ScryfallSetInfo info) async =>
      GenericSet.build(info, packImageUrl: (await packImages())[info.code]);

  /// Le ultime [count] espansioni uscite, per la schermata iniziale e la
  /// stanza. Senza elenco Scryfall (primo avvio offline) restano quelle
  /// incluse nell'app.
  Future<List<SetDefinition>> latestSets({int count = 5}) async {
    final curated = {for (final s in await SetRegistry.loadAll()) s.code: s};
    try {
      final sets = (await draftableSets()).take(count);
      return [for (final s in sets) curated[s.code] ?? await genericSet(s)];
    } catch (_) {
      return curated.values.toList();
    }
  }

  /// Espansioni con cui si puo' fare draft o sealed.
  Future<List<ScryfallSetInfo>> draftableSets({bool refresh = false}) async {
    final today = DateTime.now().toIso8601String().substring(0, 10);
    return [for (final s in await catalog(refresh: refresh)) if (s.isDraftable(today)) s];
  }

  /// Trova un set per codice: prima quelli con la bustina fedele inclusi
  /// nell'app, poi l'elenco Scryfall con la bustina standard.
  Future<SetDefinition?> findSet(String code) async {
    final curated = (await SetRegistry.loadAll()).where((s) => s.code == code).firstOrNull;
    if (curated != null) return curated;
    final info = (await catalog()).where((s) => s.code == code).firstOrNull;
    return info == null ? null : withRealBooster(await genericSet(info));
  }

  File _recipeFile(String code) => File('${cache.directory.path}/recipe_$code.json');

  /// Per un set con la bustina standard prova a usare la composizione reale
  /// di MTGJSON (e la foto della bustina). La ricetta si salva sul telefono;
  /// se MTGJSON non la ha, si riprova dopo un mese. Senza internet si resta
  /// con la bustina standard.
  Future<SetDefinition> withRealBooster(SetDefinition set) async {
    if (!set.generic) return set;
    final file = _recipeFile(set.code);
    if (await file.exists()) {
      try {
        final json = jsonDecode(await file.readAsString());
        if (json is Map<String, dynamic> && json['code'] == set.code) {
          return SetDefinition.fromJson(json);
        }
        final age = DateTime.now().difference(await file.lastModified());
        if (age < const Duration(days: 30)) return set;
      } catch (_) {
        // File rovinato: si riscarica.
      }
    }
    try {
      final info = (await catalog()).where((s) => s.code == set.code).firstOrNull;
      if (info == null) return set;
      final data = await _mtgjson.set(set.code);
      final json = data == null ? null : MtgjsonRecipe.toSetJson(data, info);
      await cache.directory.create(recursive: true);
      await file.writeAsString(jsonEncode(json ?? {'code': null, 'none': set.code}));
      return json == null ? set : SetDefinition.fromJson(json);
    } catch (_) {
      return set;
    }
  }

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
