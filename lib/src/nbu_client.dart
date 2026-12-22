import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// Адреса API офіційних курсів валют Національного банку України
final Uri nbuRatesUri = Uri.https(
  'bank.gov.ua',
  '/NBUStatService/v1/statdirectory/exchange',
  {'json': ''},
);

/// Офіційний курс однієї валюти до гривні
class const ExchangeRate({
  /// Код валюти, наприклад `USD`
  required final String code,

  /// Скільки гривень коштує одна одиниця валюти
  required final double uahRate,

  /// Дата, на яку встановлено курс, у форматі ДД.ММ.РРРР
  required final String date,
}) {
  /// Створює курс валюти із заданими полями
  this;

  /// Створює курс із запису відповіді API або кидає [FormatException]
  factory ExchangeRate.fromJson(Map<String, Object?> json) {
    try {
      return ExchangeRate(
        code: json['cc'] as String,
        uahRate: (json['rate'] as num).toDouble(),
        date: json['exchangedate'] as String,
      );
    } on TypeError {
      throw const FormatException('Некоректний запис курсу валюти');
    }
  }
}

/// Клієнт API курсів валют НБУ
class NbuRatesClient {
  final http.Client _client;

  /// Адреса, на яку надсилається запит
  final Uri uri;

  /// Створює клієнт, що надсилає запити через [_client] на адресу [uri]
  NbuRatesClient(this._client, {Uri? uri}) : uri = uri ?? nbuRatesUri;

  /// Завантажує курси на сьогодні; кидає [http.ClientException], [HttpException] або [FormatException]
  Future<List<ExchangeRate>> fetchRates() async {
    final response = await _client.get(uri);
    if (response.statusCode < HttpStatus.ok ||
        response.statusCode >= HttpStatus.multipleChoices) {
      throw HttpException(
        'Сервер відповів з кодом ${response.statusCode}',
        uri: uri,
      );
    }
    final Object? decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! List<Object?>) {
      throw const FormatException('Відповідь НБУ має бути списком');
    }
    return [
      for (final item in decoded)
        if (item is Map<String, Object?>)
          ExchangeRate.fromJson(item)
        else
          throw const FormatException('Запис курсу має бути об’єктом'),
    ];
  }
}
