import 'package:dio/dio.dart';

import '../models/exchange_rates.dart';

/// A failure the UI can explain: [key] is a translation key (see app_translations.dart).
class RatesException implements Exception {
  final String key;
  const RatesException(this.key);

  @override
  String toString() => 'RatesException($key)';
}

/// Live exchange rates over HTTP with dio. Free API, no key needed.
class RatesApi {
  RatesApi({Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              baseUrl: 'https://open.er-api.com/v6/',
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 10),
              responseType: ResponseType.json,
            ));

  final Dio _dio;

  Future<ExchangeRates> latest(String base) async {
    try {
      final res = await _dio.get<Map<String, dynamic>>('latest/$base');
      final body = res.data;
      if (body == null) throw const RatesException('rates_error_server');
      if (body['result'] != 'success') {
        throw RatesException(body['error-type'] == 'unsupported-code' ? 'rates_error_unsupported' : 'rates_error_server');
      }
      return ExchangeRates.fromJson(body);
    } on RatesException {
      rethrow;
    } on DioException catch (e) {
      switch (e.type) {
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.sendTimeout:
        case DioExceptionType.receiveTimeout:
          throw const RatesException('rates_error_timeout');
        case DioExceptionType.connectionError:
          throw const RatesException('rates_error_offline');
        case DioExceptionType.badResponse:
          throw const RatesException('rates_error_server');
        default:
          throw const RatesException('rates_error_unknown');
      }
    } catch (_) {
      // The JSON did not have the shape fromJson expects.
      throw const RatesException('rates_error_format');
    }
  }

  /// Translation key for any error that reaches the UI.
  static String messageKey(Object error) => error is RatesException ? error.key : 'rates_error_unknown';

  void close() => _dio.close();
}
