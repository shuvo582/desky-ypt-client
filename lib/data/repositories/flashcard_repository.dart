import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/api/api_client.dart';
import '../../core/constants/api_constants.dart';
import '../models/flashcard_model.dart';

/// Flashcard storage.
///
/// YPT has no working REST contract for flashcards: every `/card/*` route the
/// original client guessed answers 404, and the official app keeps its books in
/// Firestore. This repository still tries the REST paths first so older/captured
/// servers that do expose them keep working, but it falls back to a local,
/// persistent store so the Flashcards tab is usable offline and on this fork.
class FlashcardRepository {
  static const String _decksKey = 'local_flashcard_decks_v1';
  static const String _cardsKey = 'local_flashcard_cards_v1';

  final ApiClient _apiClient;

  FlashcardRepository({ApiClient? apiClient})
      : _apiClient = apiClient ?? ApiClient();

  Future<List<FlashcardDeckModel>> fetchDecks({
    String language = ApiConstants.defaultLanguage,
  }) async {
    try {
      final response = await _apiClient.post(
        '/card/book/list',
        data: {'language': language},
      );

      final data = response.data;
      if (data is Map<String, dynamic> && data['s'] == true) {
        final list = data['list'] ?? data['books'] ?? [];
        if (list is List) {
          return list
              .map((item) => FlashcardDeckModel.fromJson(item as Map<String, dynamic>))
              .toList();
        }
      }
    } catch (_) {}
    return _loadLocalDecks();
  }

  Future<FlashcardDeckModel> createDeck({
    required String title,
    required int colorInt,
    String? description,
  }) async {
    try {
      final response = await _apiClient.post(
        '/card/book/create',
        data: {
          'name': title,
          'color': colorInt,
          'description': description ?? '',
        },
      );

      final data = response.data;
      if (data is Map<String, dynamic> && data['s'] == true) {
        final bookJson = data['book'] ?? data['data'] ?? data;
        return FlashcardDeckModel.fromJson(bookJson is Map<String, dynamic> ? bookJson : {
          'id': data['id'] ?? DateTime.now().millisecondsSinceEpoch,
          'name': title,
          'color': colorInt,
          'description': description,
        });
      }
    } catch (_) {}

    final deck = FlashcardDeckModel(
      id: DateTime.now().microsecondsSinceEpoch,
      title: title,
      description: description,
      colorInt: colorInt,
      createdAt: DateTime.now(),
    );
    await _ignoreLocalErrors(() async {
      final decks = await _loadLocalDecks();
      await _saveLocalDecks([...decks, deck]);
    });
    return deck;
  }

  Future<bool> deleteDeck(int deckId) async {
    try {
      final response = await _apiClient.post(
        '/card/book/delete',
        data: {'id': deckId, 'book_id': deckId},
      );
      final data = response.data;
      if (data is Map<String, dynamic> && data['s'] == true) {
        await _ignoreLocalErrors(() => _removeLocalDeck(deckId));
        return true;
      }
    } catch (_) {}

    await _ignoreLocalErrors(() => _removeLocalDeck(deckId));
    return true;
  }

  Future<List<FlashcardModel>> fetchCards(int deckId) async {
    try {
      final response = await _apiClient.post(
        '/card/list',
        data: {'book_id': deckId},
      );

      final data = response.data;
      if (data is Map<String, dynamic> && data['s'] == true) {
        final list = data['list'] ?? data['cards'] ?? [];
        if (list is List) {
          return list
              .map((item) => FlashcardModel.fromJson(item as Map<String, dynamic>))
              .toList();
        }
      }
    } catch (_) {}
    final cards = await _loadLocalCards();
    return cards.where((c) => c.deckId == deckId).toList();
  }

  Future<FlashcardModel> createCard({
    required int deckId,
    required String front,
    required String back,
    String? hint,
  }) async {
    try {
      final response = await _apiClient.post(
        '/card/create',
        data: {
          'book_id': deckId,
          'question': front,
          'answer': back,
          'hint': hint ?? '',
        },
      );

      final data = response.data;
      if (data is Map<String, dynamic> && data['s'] == true) {
        final cardJson = data['card'] ?? data['data'] ?? data;
        return FlashcardModel.fromJson(cardJson is Map<String, dynamic> ? cardJson : {
          'id': data['id'] ?? DateTime.now().millisecondsSinceEpoch,
          'book_id': deckId,
          'question': front,
          'answer': back,
          'hint': hint,
        });
      }
    } catch (_) {}

    final card = FlashcardModel(
      id: DateTime.now().microsecondsSinceEpoch,
      deckId: deckId,
      front: front,
      back: back,
      hint: hint,
    );
    await _ignoreLocalErrors(() async {
      final cards = await _loadLocalCards();
      await _saveLocalCards([...cards, card]);
      await _bumpLocalDeckCount(deckId, 1);
    });
    return card;
  }

  Future<bool> deleteCard(int cardId) async {
    try {
      final response = await _apiClient.post(
        '/card/delete',
        data: {'id': cardId, 'card_id': cardId},
      );
      final data = response.data;
      if (data is Map<String, dynamic> && data['s'] == true) {
        await _ignoreLocalErrors(() => _removeLocalCard(cardId));
        return true;
      }
    } catch (_) {}

    await _ignoreLocalErrors(() => _removeLocalCard(cardId));
    return true;
  }

  Future<bool> submitReview({
    required int cardId,
    required int easeFactor,
  }) async {
    try {
      final response = await _apiClient.post(
        '/card/review',
        data: {
          'id': cardId,
          'card_id': cardId,
          'ease_factor': easeFactor,
        },
      );
      final data = response.data;
      if (data is Map<String, dynamic> && data['s'] == true) {
        return true;
      }
    } catch (_) {}

    await _ignoreLocalErrors(() async {
      final cards = await _loadLocalCards();
      final updated = cards.map((card) {
        if (card.id != cardId) return card;
        return card.copyWith(
          reviewCount: card.reviewCount + 1,
          easeFactor: easeFactor,
          lastReviewedAt: DateTime.now(),
        );
      }).toList();
      await _saveLocalCards(updated);
    });
    return true;
  }

  Future<List<FlashcardDeckModel>> _loadLocalDecks() async {
    final prefs = await SharedPreferences.getInstance();
    return _decodeList(prefs.getString(_decksKey))
        .map(FlashcardDeckModel.fromJson)
        .toList();
  }

  Future<void> _saveLocalDecks(List<FlashcardDeckModel> decks) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _decksKey,
      jsonEncode(decks.map((deck) => deck.toJson()).toList()),
    );
  }

  Future<List<FlashcardModel>> _loadLocalCards() async {
    final prefs = await SharedPreferences.getInstance();
    return _decodeList(prefs.getString(_cardsKey))
        .map(FlashcardModel.fromJson)
        .toList();
  }

  Future<void> _saveLocalCards(List<FlashcardModel> cards) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _cardsKey,
      jsonEncode(cards.map((card) => card.toJson()).toList()),
    );
  }

  Future<void> _removeLocalDeck(int deckId) async {
    final decks = await _loadLocalDecks();
    final cards = await _loadLocalCards();
    await _saveLocalDecks(decks.where((deck) => deck.id != deckId).toList());
    await _saveLocalCards(cards.where((card) => card.deckId != deckId).toList());
  }

  Future<void> _removeLocalCard(int cardId) async {
    final cards = await _loadLocalCards();
    final removed = cards.where((card) => card.id == cardId).toList();
    await _saveLocalCards(cards.where((card) => card.id != cardId).toList());
    for (final card in removed) {
      await _bumpLocalDeckCount(card.deckId, -1);
    }
  }

  Future<void> _bumpLocalDeckCount(int deckId, int delta) async {
    final decks = await _loadLocalDecks();
    await _saveLocalDecks(decks.map((deck) {
      if (deck.id != deckId) return deck;
      final next = deck.cardCount + delta;
      return deck.copyWith(cardCount: next < 0 ? 0 : next);
    }).toList());
  }

  Future<void> _ignoreLocalErrors(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {}
  }

  List<Map<String, dynamic>> _decodeList(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
      }
    } catch (_) {}
    return const [];
  }
}
