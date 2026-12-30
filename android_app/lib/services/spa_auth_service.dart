import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

const spaAuthCallbackUrl = 'com.ghanaian.spa.app://login-callback/';

class SpaSecureAuthStorage extends LocalStorage {
  const SpaSecureAuthStorage();

  static const _storage = FlutterSecureStorage();

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> hasAccessToken() =>
      _storage.containsKey(key: supabasePersistSessionKey);

  @override
  Future<String?> accessToken() =>
      _storage.read(key: supabasePersistSessionKey);

  @override
  Future<void> removePersistedSession() =>
      _storage.delete(key: supabasePersistSessionKey);

  @override
  Future<void> persistSession(String persistSessionString) => _storage.write(
    key: supabasePersistSessionKey,
    value: persistSessionString,
  );
}

class SpaAuthException implements Exception {
  const SpaAuthException(this.message);

  final String message;

  @override
  String toString() => message;
}

class SpaAuthService {
  SpaAuthService._();

  static final instance = SpaAuthService._();
  static SupabaseClient? _client;

  static bool get isConfigured => _client != null;
  static bool get isSignedIn => _client?.auth.currentSession != null;
  static String? get userId => _client?.auth.currentUser?.id;
  static String? get email => _client?.auth.currentUser?.email;

  /// What to call the player: their chosen name, or the start of their email.
  static String get playerName {
    final metadata = _client?.auth.currentUser?.userMetadata;
    for (final name in [
      metadata?['display_name'],
      metadata?['full_name'],
      metadata?['name'],
      email?.split('@').first,
    ]) {
      if (name is String && name.trim().isNotEmpty) return name.trim();
    }
    return isSignedIn ? 'Spa Player' : 'Guest';
  }

  static Stream<AuthState>? get authStateChanges =>
      _client?.auth.onAuthStateChange;

  static void configure(SupabaseClient client) {
    _client = client;
  }

  Future<AuthResponse> signUp({
    required String displayName,
    required String email,
    required String password,
  }) {
    final client = _requireClient();
    return _run(
      () => client.auth.signUp(
        email: email.trim().toLowerCase(),
        password: password,
        emailRedirectTo: spaAuthCallbackUrl,
        data: {'display_name': displayName.trim()},
      ),
    );
  }

  Future<AuthResponse> signIn({
    required String email,
    required String password,
  }) {
    final client = _requireClient();
    return _run(
      () => client.auth.signInWithPassword(
        email: email.trim().toLowerCase(),
        password: password,
      ),
    );
  }

  Future<bool> signInWithGoogle() {
    final client = _requireClient();
    return _run(
      () => client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: spaAuthCallbackUrl,
        queryParams: const {'prompt': 'select_account'},
      ),
    );
  }

  Future<void> signOut() {
    final client = _requireClient();
    return _run(client.auth.signOut);
  }

  SupabaseClient _requireClient() {
    final client = _client;
    if (client == null) {
      throw const SpaAuthException(
        'Connect the Supabase project to enable account access.',
      );
    }
    return client;
  }

  Future<T> _run<T>(Future<T> Function() operation) async {
    try {
      return await operation();
    } on AuthException catch (error) {
      throw SpaAuthException(_friendlyMessage(error.message));
    } catch (_) {
      throw const SpaAuthException(
        'Could not reach the account service. Check your connection and try again.',
      );
    }
  }

  String _friendlyMessage(String message) {
    final normalized = message.toLowerCase();
    if (normalized.contains('invalid login credentials')) {
      return 'The email or password is incorrect.';
    }
    if (normalized.contains('email not confirmed')) {
      return 'Confirm your email using the link we sent, then log in.';
    }
    if (normalized.contains('already registered') ||
        normalized.contains('already been registered')) {
      return 'An account may already use that email. Try logging in.';
    }
    if (normalized.contains('provider is not enabled') ||
        normalized.contains('unsupported provider')) {
      return 'Google sign-in is not enabled for this app yet.';
    }
    if (normalized.contains('rate limit') ||
        normalized.contains('too many requests')) {
      return 'Too many attempts. Wait a moment and try again.';
    }
    return 'We could not complete that account request. Check your details and try again.';
  }
}
