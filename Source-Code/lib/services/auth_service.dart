import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../models/auth_user.dart';
import 'visora_api_client.dart';

abstract interface class AuthTokenStorage {
  Future<String?> readToken();
  Future<void> writeToken(String token);
  Future<void> deleteToken();
}

class SecureAuthTokenStorage implements AuthTokenStorage {
  SecureAuthTokenStorage({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const String _tokenKey = 'visora_access_token';
  final FlutterSecureStorage _storage;

  @override
  Future<String?> readToken() => _storage.read(key: _tokenKey);

  @override
  Future<void> writeToken(String token) =>
      _storage.write(key: _tokenKey, value: token);

  @override
  Future<void> deleteToken() => _storage.delete(key: _tokenKey);
}

class AuthServiceException implements Exception {
  const AuthServiceException(this.message);

  final String message;

  @override
  String toString() => message;
}

class AuthService extends ChangeNotifier {
  AuthService({AuthTokenStorage? tokenStorage, VisoraApiClient? apiClient})
    : _tokenStorage = tokenStorage ?? SecureAuthTokenStorage(),
      _injectedApiClient = apiClient;

  final AuthTokenStorage _tokenStorage;
  final VisoraApiClient? _injectedApiClient;
  late final VisoraApiClient _apiClient =
      _injectedApiClient ??
      VisoraApiClient(accessTokenProvider: readAccessToken);

  AuthUser? _currentUser;
  AuthUser? get currentUser => _currentUser;

  bool _isRestoring = true;
  bool get isRestoring => _isRestoring;

  bool _isBusy = false;
  bool get isBusy => _isBusy;

  String? _restoreError;
  String? get restoreError => _restoreError;

  VisoraApiClient get apiClient => _apiClient;

  Future<void> restoreSession() async {
    _isRestoring = true;
    _restoreError = null;
    notifyListeners();
    try {
      final String? token = await _tokenStorage.readToken();
      if (token == null || token.trim().isEmpty) {
        _currentUser = null;
        return;
      }
      final Map<String, dynamic> response = await _apiClient.get(
        'auth/me',
        token: token,
        authenticated: true,
      );
      _currentUser = _readUser(response);
    } on VisoraApiException catch (error) {
      if (error.statusCode == 401) {
        try {
          await _tokenStorage.deleteToken();
          _currentUser = null;
        } on PlatformException catch (storageError) {
          _restoreError =
              'Your session expired, but it could not be cleared securely: '
              '${storageError.message ?? storageError.code}';
        }
      } else {
        _restoreError = error.message;
      }
    } on PlatformException catch (error) {
      _restoreError =
          'Secure session storage is unavailable: ${error.message ?? error.code}';
    } on FormatException catch (error) {
      _restoreError = error.message;
    } on AuthServiceException catch (error) {
      _restoreError = error.message;
    } finally {
      _isRestoring = false;
      notifyListeners();
    }
  }

  Future<void> signIn({required String email, required String password}) async {
    _setBusy(true);
    try {
      final Map<String, dynamic> response = await _apiClient.post(
        'auth/login',
        body: <String, dynamic>{
          'email': email.trim().toLowerCase(),
          'password': password,
        },
      );
      await _saveSession(response);
    } on PlatformException catch (error) {
      throw AuthServiceException(
        'Could not securely save your session: '
        '${error.message ?? error.code}',
      );
    } finally {
      _setBusy(false);
    }
  }

  Future<void> register({
    required String name,
    required String email,
    required String password,
    String phone = '',
    String unit = '',
  }) async {
    _setBusy(true);
    try {
      final Map<String, dynamic> response = await _apiClient.post(
        'auth/register',
        body: <String, dynamic>{
          'name': name.trim(),
          'email': email.trim().toLowerCase(),
          'password': password,
          if (phone.trim().isNotEmpty) 'phone': phone.trim(),
          if (unit.trim().isNotEmpty) 'unit': unit.trim(),
        },
      );
      await _saveSession(response);
    } on PlatformException catch (error) {
      throw AuthServiceException(
        'The account was created, but its session could not be stored securely: '
        '${error.message ?? error.code}',
      );
    } finally {
      _setBusy(false);
    }
  }

  Future<String?> readAccessToken() async {
    try {
      return await _tokenStorage.readToken();
    } on PlatformException catch (error) {
      throw AuthServiceException(
        'Secure session storage is unavailable: '
        '${error.message ?? error.code}',
      );
    }
  }

  Future<void> signOut() async {
    _setBusy(true);
    try {
      await _tokenStorage.deleteToken();
      _currentUser = null;
      _restoreError = null;
    } on PlatformException catch (error) {
      throw AuthServiceException(
        'Could not securely clear your session: '
        '${error.message ?? error.code}',
      );
    } finally {
      _setBusy(false);
    }
  }

  Future<void> _saveSession(Map<String, dynamic> response) async {
    final Object? rawToken = response['token'];
    if (rawToken is! String || rawToken.trim().isEmpty) {
      throw const AuthServiceException(
        'The authentication service returned no session token.',
      );
    }
    final AuthUser user = _readUser(response);
    await _tokenStorage.writeToken(rawToken);
    _currentUser = user;
    _restoreError = null;
  }

  AuthUser _readUser(Map<String, dynamic> response) {
    try {
      return AuthUser.fromJson(response['user']);
    } on FormatException catch (error) {
      throw AuthServiceException(error.message);
    }
  }

  void _setBusy(bool value) {
    _isBusy = value;
    notifyListeners();
  }

  @override
  void dispose() {
    if (_injectedApiClient == null) _apiClient.close();
    super.dispose();
  }
}
