import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:desky/core/api/api_client.dart';
import 'package:desky/data/repositories/flashcard_repository.dart';

/// The live YPT `/card/*` routes answer 404. The repository must keep the
/// Flashcards tab usable by falling back to its local persistent store.
class _OfflineApiClient extends ApiClient {
  _OfflineApiClient() : super(customDio: Dio());

  @override
  Future<Response<dynamic>> post(
    String path, {
    dynamic data,
    Options? options,
    String? baseUrl,
  }) async {
    return Response<dynamic>(
      requestOptions: RequestOptions(path: path),
      data: '<!doctype html><title>Not Found</title>',
      statusCode: 404,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FlashcardRepository repository;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    repository = FlashcardRepository(apiClient: _OfflineApiClient());
  });

  test('decks, cards and reviews persist locally when REST is unavailable',
      () async {
    expect(await repository.fetchDecks(), isEmpty);

    final deck = await repository.createDeck(
      title: 'Biologia',
      colorInt: 4292557552,
      description: 'Genética',
    );
    final decks = await repository.fetchDecks();
    expect(decks, hasLength(1));
    expect(decks.single.title, 'Biologia');
    expect(decks.single.cardCount, 0);

    final card = await repository.createCard(
      deckId: deck.id,
      front: 'O que é mitocôndria?',
      back: 'Produção de ATP',
    );
    final cards = await repository.fetchCards(deck.id);
    expect(cards, hasLength(1));
    expect(cards.single.front, 'O que é mitocôndria?');

    final refreshedDeck = (await repository.fetchDecks()).single;
    expect(refreshedDeck.cardCount, 1);

    expect(await repository.submitReview(cardId: card.id, easeFactor: 3), isTrue);
    final reviewed = (await repository.fetchCards(deck.id)).single;
    expect(reviewed.reviewCount, 1);
    expect(reviewed.easeFactor, 3);

    expect(await repository.deleteCard(card.id), isTrue);
    expect(await repository.fetchCards(deck.id), isEmpty);
    expect((await repository.fetchDecks()).single.cardCount, 0);

    expect(await repository.deleteDeck(deck.id), isTrue);
    expect(await repository.fetchDecks(), isEmpty);
  });
}
