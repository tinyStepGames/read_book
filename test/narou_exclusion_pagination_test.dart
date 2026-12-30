import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_book/services/narou_api_client.dart';

class _SearchAdapter implements HttpClientAdapter {
  final bool excludeAll;
  final List<RequestOptions> requests = [];

  _SearchAdapter({this.excludeAll = false});

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);

    final start = int.parse(options.queryParameters['st'].toString());
    final limit = int.parse(options.queryParameters['lim'].toString());

    final entries = List.generate(limit, (offset) {
      final number = start + offset;
      final excluded = excludeAll || number % 10 == 0;

      return <String, dynamic>{
        'ncode': 'N${number.toString().padLeft(4, '0')}AA',
        'title': '異世界 ${excluded ? '除外対象 ' : ''}作品$number',
        'writer': 'テスト作者',
        'userid': 123,
        'story': 'テスト用のあらすじ',
        'keyword': '異世界',
      };
    });

    return ResponseBody.fromString(
      jsonEncode([
        {'allcount': 500},
        ...entries,
      ]),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json; charset=utf-8'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('除外した分を補充せず、各ページの取得範囲を重ねない', () async {
    final adapter = _SearchAdapter();
    final client = NarouApiClient(httpClientAdapter: adapter);

    final first = await client.search(word: '異世界 -除外対象', limit: 50, start: 1);
    final second = await client.search(word: '異世界 -除外対象', limit: 50, start: 51);

    expect(adapter.requests, hasLength(2));
    expect(adapter.requests[0].queryParameters['lim'], '50');
    expect(adapter.requests[0].queryParameters['st'], '1');
    expect(adapter.requests[1].queryParameters['lim'], '50');
    expect(adapter.requests[1].queryParameters['st'], '51');

    expect(first, hasLength(45));
    expect(second, hasLength(45));
    expect(first.last.ncode, 'N0049AA');
    expect(second.first.ncode, 'N0051AA');

    final firstIds = first.map((work) => work.ncode).toSet();
    final secondIds = second.map((work) => work.ncode).toSet();
    expect(firstIds.intersection(secondIds), isEmpty);

    expect(
      [...first, ...second].any((work) => work.title.contains('除外対象')),
      isFalse,
    );

    for (final request in adapter.requests) {
      expect(request.queryParameters.containsKey('notword'), isFalse);
      expect(request.queryParameters['word'], '異世界');
    }
  });

  test('除外語がない場合は通常どおり50件を返す', () async {
    final adapter = _SearchAdapter();
    final client = NarouApiClient(httpClientAdapter: adapter);

    final results = await client.search(word: '異世界', limit: 50, start: 1);

    expect(results, hasLength(50));
    expect(adapter.requests, hasLength(1));
    expect(adapter.requests.single.queryParameters['lim'], '50');
  });

  test('全件が除外対象でも補充のための追加取得をしない', () async {
    final adapter = _SearchAdapter(excludeAll: true);
    final client = NarouApiClient(httpClientAdapter: adapter);

    final results = await client.search(word: '異世界 -除外対象', limit: 50, start: 1);

    expect(results, isEmpty);
    expect(adapter.requests, hasLength(1));
    expect(adapter.requests.single.queryParameters['lim'], '50');
  });

  test('50件以外の指定でも除外検索の取得件数を増やさない', () async {
    final adapter = _SearchAdapter();
    final client = NarouApiClient(httpClientAdapter: adapter);

    final results = await client.search(word: '異世界 -除外対象', limit: 20, start: 1);

    expect(results, hasLength(18));
    expect(adapter.requests, hasLength(1));
    expect(adapter.requests.single.queryParameters['lim'], '20');
  });
}
