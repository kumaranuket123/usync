import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:usync/core/utils/network_errors.dart';

class _Coded implements Exception {
  _Coded(this.code);
  final String code;
}

class _Status implements Exception {
  _Status(this.statusCode);
  final String statusCode; // as on a StorageException
}

class ClientException implements Exception {
  @override
  String toString() => 'ClientException: x';
}

void main() {
  test('connection problems are network errors', () {
    expect(isNetworkError(const SocketException('Failed host lookup')), isTrue);
    expect(isNetworkError(TimeoutException('slow')), isTrue);
    expect(isNetworkError(ClientException()), isTrue);
    expect(isNetworkError(Exception('SocketException: Network is unreachable')), isTrue);
  });

  test('a gateway or server outage (5xx) is a network error', () {
    expect(isNetworkError(_Coded('502')), isTrue);
    expect(isNetworkError(_Coded('503')), isTrue);
  });

  test('storage statusCode, PostgREST overload codes and 408 are retried', () {
    expect(isNetworkError(_Status('503')), isTrue);
    expect(isNetworkError(_Status('504')), isTrue);
    expect(isNetworkError(_Coded('PGRST002')), isTrue);
    expect(isNetworkError(_Coded('PGRST003')), isTrue);
    expect(isNetworkError(_Coded('PGRST301')), isTrue);
    expect(isNetworkError(_Coded('408')), isTrue);
    expect(isNetworkError(_Status('400')), isFalse);
  });

  test('rejections are not network errors', () {
    expect(isNetworkError(_Coded('23505')), isFalse); // duplicate key
    expect(isNetworkError(_Coded('42501')), isFalse); // permission denied
    expect(isNetworkError(_Coded('401')), isFalse);
    expect(isNetworkError(StateError('bug')), isFalse);
  });
}
