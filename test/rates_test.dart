import 'dart:convert';
import 'dart:typed_data';

import 'package:budget_ai/models/exchange_rates.dart';
import 'package:budget_ai/screens/rate_detail_screen.dart';
import 'package:budget_ai/services/rates_api.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Answers every request with a fixed response, or throws a DioException of [errorType].
class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter({this.body, this.status = 200, this.errorType});

  final Object? body;
  final int status;
  final DioExceptionType? errorType;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    if (errorType != null) throw DioException(requestOptions: options, type: errorType!);
    return ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

RatesApi _api(_FakeAdapter adapter) => RatesApi(dio: Dio(BaseOptions(baseUrl: 'https://example.test/'))..httpClientAdapter = adapter);

const _ok = {
  'result': 'success',
  'base_code': 'USD',
  'time_last_update_unix': 1766000000,
  'rates': {'USD': 1, 'EGP': 50.5, 'EUR': 0.9, 'ZZZ': 3},
};

void main() {
  group('ExchangeRates.fromJson', () {
    test('parses rates, drops the base, puts known currencies first', () {
      final r = ExchangeRates.fromJson(_ok);
      expect(r.base, 'USD');
      expect(r.rates.map((e) => e.code), ['EUR', 'EGP', 'ZZZ']);
      expect(r.byCode('EGP')!.value, 50.5);
      expect(r.search('pound').single.code, 'EGP');
      expect(r.search('nothing'), isEmpty);
    });
  });

  group('RatesApi', () {
    test('returns parsed data on success', () async {
      final r = await _api(_FakeAdapter(body: _ok)).latest('USD');
      expect(r.rates.length, 3);
    });

    test('maps API error result to a message key', () async {
      final api = _api(_FakeAdapter(body: {'result': 'error', 'error-type': 'unsupported-code'}));
      expect(() => api.latest('XXX'), throwsA(isA<RatesException>().having((e) => e.key, 'key', 'rates_error_unsupported')));
    });

    test('maps timeouts, offline and HTTP errors', () async {
      Future<String> keyFor(_FakeAdapter a) async {
        try {
          await _api(a).latest('USD');
          return 'none';
        } on RatesException catch (e) {
          return e.key;
        }
      }

      expect(await keyFor(_FakeAdapter(errorType: DioExceptionType.receiveTimeout)), 'rates_error_timeout');
      expect(await keyFor(_FakeAdapter(errorType: DioExceptionType.connectionError)), 'rates_error_offline');
      expect(await keyFor(_FakeAdapter(body: {'x': 1}, status: 500)), 'rates_error_server');
      expect(await keyFor(_FakeAdapter(body: {'result': 'success', 'rates': 'bad'})), 'rates_error_format');
    });
  });

  group('ConverterForm', () {
    final args = RateDetailArgs(base: 'USD', entry: const RateEntry(code: 'EGP', value: 50), updatedAt: DateTime(2026));

    Future<void> pump(WidgetTester t) => t.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: ConverterForm(args: args)))));

    testWidgets('rejects empty and zero amounts, converts a valid one', (t) async {
      await pump(t);
      await t.tap(find.byType(ElevatedButton));
      await t.pump();
      expect(find.text('rates_amount_required'), findsOneWidget);

      await t.enterText(find.byType(TextFormField), '0');
      await t.tap(find.byType(ElevatedButton));
      await t.pump();
      expect(find.text('rates_amount_positive'), findsOneWidget);

      await t.enterText(find.byType(TextFormField), '10');
      await t.tap(find.byType(ElevatedButton));
      await t.pump();
      expect(find.text('500 EGP'), findsOneWidget);

      // Swap direction: 10 EGP -> 0.2 USD
      await t.tap(find.byIcon(Icons.swap_horiz_rounded));
      await t.pump();
      await t.tap(find.byType(ElevatedButton));
      await t.pump();
      expect(find.text('0.2 USD'), findsOneWidget);
    });
  });
}
