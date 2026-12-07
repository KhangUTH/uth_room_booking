import 'dart:async' show TimeoutException;
import 'dart:io' show SocketException;

import 'package:http/http.dart' show ClientException;
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthRetryableFetchException;

bool isConnectionFailure(Object? error) => switch (error) {
  SocketException() || ClientException() || TimeoutException() => true,
  AuthRetryableFetchException(statusCode: null) => true,
  _ => false,
};
