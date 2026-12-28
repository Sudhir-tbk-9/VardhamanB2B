import 'dart:convert';

/// Reading Pay2Corp replies. The bank's decrypted answer comes as JSON, as
/// a map, or as a Java `Map.toString()` string such as
/// `{errorStatus=0, collectResponseMessage={user-code=X, pid-balance=0}}`.

/// [value] as a map: a map as it is, a string as JSON or else as a Java map
/// string; null when it is neither.
Map<String, Object?>? asMap(Object? value) {
  if (value is Map) {
    return value.map((key, v) => MapEntry('$key', v));
  }

  if (value is! String || value.trim().isEmpty) {
    return null;
  }

  try {
    final decoded = jsonDecode(value);

    if (decoded is Map) {
      return decoded.map((key, v) => MapEntry('$key', v));
    }
  } catch (_) {
    // Not JSON: a Java map string.
  }

  final parsed = parseJavaMapString(value);

  return parsed is Map<String, Object?> ? parsed : null;
}

/// [value] as a list of maps (statement rows, bank accounts); empty when it
/// is none.
List<Map<String, Object?>> asMapList(Object? value) {
  Object? list = value;

  if (value is String && value.trim().isNotEmpty) {
    try {
      list = jsonDecode(value);
    } catch (_) {
      list = parseJavaMapString(value);
    }
  }

  if (list is! List) {
    return const [];
  }

  return list.map(asMap).whereType<Map<String, Object?>>().toList();
}

/// "", "null" and null as null; anything else as trimmed text.
String? clean(Object? value) {
  final text = value?.toString().trim();

  return text == null || text.isEmpty || text.toLowerCase() == 'null'
      ? null
      : text;
}

/// A Java `Map.toString()` / `List.toString()` string as maps, lists and
/// strings. A value holding a comma is cut at it; error messages are read
/// with [errorMessageOf] instead.
Object? parseJavaMapString(String input) {
  final text = input.trim();
  var pos = 0;

  Object? parseValue() {
    while (pos < text.length && text[pos] == ' ') {
      pos++;
    }

    if (pos < text.length && text[pos] == '{') {
      pos++;
      final map = <String, Object?>{};

      while (pos < text.length && text[pos] != '}') {
        final keyStart = pos;

        while (pos < text.length && text[pos] != '=' && text[pos] != '}') {
          pos++;
        }

        final key = text.substring(keyStart, pos).trim();

        if (pos < text.length && text[pos] == '=') {
          pos++;
          map[key] = parseValue();
        } else {
          break;
        }

        if (pos < text.length && text[pos] == ',') {
          pos++;
        }
      }

      if (pos < text.length && text[pos] == '}') {
        pos++;
      }

      return map;
    }

    if (pos < text.length && text[pos] == '[') {
      pos++;
      final list = <Object?>[];

      while (pos < text.length && text[pos] != ']') {
        list.add(parseValue());

        if (pos < text.length && text[pos] == ',') {
          pos++;
        } else if (pos < text.length && text[pos] != ']') {
          // Not a separator: skip it so the loop always moves on.
          pos++;
        }
      }

      if (pos < text.length && text[pos] == ']') {
        pos++;
      }

      return list;
    }

    final start = pos;

    while (pos < text.length &&
        text[pos] != ',' &&
        text[pos] != '}' &&
        text[pos] != ']') {
      pos++;
    }

    return text.substring(start, pos).trim();
  }

  return parseValue();
}

/// The bank's errorMessage, whole even when it holds commas: read from the
/// raw string rather than the parsed map.
String? errorMessageOf(Object? raw, Map<String, Object?>? parsed) {
  if (raw is String) {
    final match = RegExp(
      r'errorMessage\s*[=:]\s*"?(.*?)"?(?=,\s*"?(?:errorStatus|collectResponseMessage)"?\s*[=:]|\}\s*$)',
    ).firstMatch(raw.trim());

    final message = clean(match?.group(1));

    if (message != null) {
      return message;
    }
  }

  return clean(parsed?['errorMessage']);
}

/// One reply of the Pay2Corp orchestrator, read.
class Pay2CorpReply {
  const Pay2CorpReply({
    required this.reachedJde,
    required this.jdeStatus,
    required this.raw,
    required this.decrypted,
    required this.errorStatus,
    required this.errorMessage,
    required this.message,
  });

  /// False when no reply came at all (network) or it was not HTTP 200.
  final bool reachedJde;

  /// `jde__status`: SUCCESS / ERROR, upper case; null when missing.
  final String? jdeStatus;

  /// The whole reply body, for the log and for error codes such as 8017.
  final Object? raw;

  /// `decryptedData` (or `decryptedText`) read as a map.
  final Map<String, Object?>? decrypted;

  /// `errorStatus` of the bank: "0" success, "1" bank error.
  final String? errorStatus;

  final String? errorMessage;

  /// `collectResponseMessage` read as a map (the bank's answer).
  final Map<String, Object?>? message;

  bool get isBankSuccess => errorStatus == '0' && message != null;

  bool get isBankError => errorStatus == '1';

  /// Text of the whole reply, to look for a bank code in.
  String get rawText => raw is String ? raw as String : jsonEncode(raw);

  /// Why the call did not give an answer, for the user: the bank's own
  /// message, or the bank's error code when JDE could not reach it (e.g.
  /// 503 with ERRORCODE 8010), or that JDE did not answer.
  String get failureText {
    if (errorMessage != null) return errorMessage!;

    final code = RegExp(r'ERRORCODE\\?"\s*:\s*\\?"(\w+)').firstMatch(rawText);

    if (code != null) {
      return 'The bank service is not responding (error ${code.group(1)}). '
          'Please try again later.';
    }

    if (raw == null) return 'No answer from the server. Please try again.';

    return 'The bank did not answer. Please try again later.';
  }

  factory Pay2CorpReply.of({int? statusCode, Object? data}) {
    final body = data is String ? (asMap(data) ?? data) : data;

    final outer = body is Map ? asMap(body) : null;

    final decryptedRaw = outer?['decryptedData'] ?? outer?['decryptedText'];

    final decrypted = asMap(decryptedRaw);

    return Pay2CorpReply(
      reachedJde: statusCode == 200,
      jdeStatus: clean(outer?['jde__status'])?.toUpperCase(),
      raw: data,
      decrypted: decrypted,
      errorStatus: clean(decrypted?['errorStatus']),
      errorMessage: errorMessageOf(decryptedRaw, decrypted),
      message: asMap(decrypted?['collectResponseMessage']),
    );
  }
}
