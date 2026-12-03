
import 'package:flutter/material.dart';

import '../models/auth_user.dart';
import '../services/auth_service.dart';

class LoginScreen extends StatefulWidget {
  final VoidCallback onLogin;

  const LoginScreen({
    super.key,
    required this.onLogin,
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final AuthService _authService = AuthService.instance;
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isLoading = false;
  bool _isRegisterMode = false;
  bool _obscurePassword = true;
  bool _isOnline = true;

  AuthUser? _savedSession;

  static const forestGreen = Color(0xFF14532D);

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    await _authService.initialize();

    if (!mounted) return;

    _savedSession = await _authService.getSavedSession();
    _isOnline = _authService.isOnlineNotifier.value;

    _authService.isOnlineNotifier.addListener(
      _onConnectivityChanged,
    );

    if (mounted) setState(() {});
  }

  void _onConnectivityChanged() {
    if (!mounted) return;

    setState(() {
      _isOnline = _authService.isOnlineNotifier.value;
    });
  }

  @override
  void dispose() {
    _authService.isOnlineNotifier.removeListener(
      _onConnectivityChanged,
    );

    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();

    super.dispose();
  }

  Future<void> _handleGoogleLogin() async {
    if (_isLoading) return;

    setState(() => _isLoading = true);

    try {
      final result = await _authService.signInWithGoogle();

      if (!mounted) return;

      await _handleAuthResult(result);
    } finally {
      if (mounted) {
        final saved = await _authService.getSavedSession();

        setState(() {
          _savedSession = saved;
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _handleEmailAuth() async {
    if (_isLoading) return;

    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      final AuthResult result;

      if (_isRegisterMode) {
        result = await _authService.registerWithEmail(
          name: _nameController.text,
          email: _emailController.text,
          password: _passwordController.text,
        );
      } else {
        result = await _authService.signInWithEmail(
          email: _emailController.text,
          password: _passwordController.text,
        );
      }

      if (!mounted) return;

      await _handleAuthResult(result);
    } finally {
      if (mounted) {
        final saved = await _authService.getSavedSession();

        setState(() {
          _savedSession = saved;
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _handleAuthResult(AuthResult result) async {
    if (!mounted) return;

    if (result.status == AuthStatus.success) {
      _showMessage(
        result.message,
        isError: false,
      );

      widget.onLogin();
      return;
    }

    if (result.status == AuthStatus.offlineSuccess) {
      _showMessage(
        result.message,
        isWarning: true,
      );

      widget.onLogin();
      return;
    }

    if (result.status == AuthStatus.offlineNoSession) {
      _showMessage(
        result.message,
        isError: true,
      );
      return;
    }

    if (result.status == AuthStatus.cancelled) {
      _showMessage(
        result.message,
        isError: false,
      );
      return;
    }

    _showMessage(
      result.message,
      isError: true,
    );
  }

  Future<void> _handleOfflineLogin() async {
    if (_isLoading) return;

    setState(() => _isLoading = true);

    try {
      final result = await _authService.signInOffline();

      if (!mounted) return;

      await _handleAuthResult(result);
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _showMessage(
    String message, {
    bool isError = false,
    bool isWarning = false,
  }) {
    Color background = forestGreen;
    IconData icon = Icons.check_circle_outline;

    if (isError) {
      background = const Color(0xFFB91C1C);
      icon = Icons.error_outline;
    } else if (isWarning) {
      background = const Color(0xFFD97706);
      icon = Icons.wifi_off_rounded;
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Row(
            children: [
              Icon(icon, color: Colors.white),
              const SizedBox(width: 10),
              Expanded(child: Text(message)),
            ],
          ),
          backgroundColor: background,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 4),
        ),
      );
  }

  String? _validateEmail(String? value) {
    final email = value?.trim() ?? '';

    if (email.isEmpty) {
      return 'Email wajib diisi.';
    }

    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
        .hasMatch(email)) {
      return 'Format email tidak valid.';
    }

    return null;
  }

  String? _validatePassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Password wajib diisi.';
    }

    if (value.length < 6) {
      return 'Password minimal 6 karakter.';
    }

    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: 24,
              vertical: 20,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: _networkBadge(),
                  ),

                  const SizedBox(height: 22),

                  _header(),

                  const SizedBox(height: 30),

                  _welcomeCard(),

                  const SizedBox(height: 28),

                  Text(
                    _isRegisterMode
                        ? 'Buat Akun SEMIS'
                        : 'Selamat Datang',
                    style: const TextStyle(
                      fontSize: 23,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF0F172A),
                    ),
                  ),

                  const SizedBox(height: 6),

                  Text(
                    _isRegisterMode
                        ? 'Daftarkan akun untuk mulai menggunakan SEMIS.'
                        : 'Masuk untuk mengelola data ternak dan silsilah domba.',
                    style: const TextStyle(
                      color: Color(0xFF64748B),
                      fontSize: 13.5,
                      height: 1.5,
                    ),
                  ),

                  const SizedBox(height: 22),

                  _googleButton(),

                  const SizedBox(height: 20),

                  const Row(
                    children: [
                      Expanded(child: Divider()),
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: 12),
                        child: Text(
                          'ATAU DENGAN EMAIL',
                          style: TextStyle(
                            color: Color(0xFF94A3B8),
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Expanded(child: Divider()),
                    ],
                  ),

                  const SizedBox(height: 20),

                  _emailForm(),

                  const SizedBox(height: 12),

                  SizedBox(
                    height: 52,
                    child: FilledButton(
                      onPressed:
                          _isLoading ? null : _handleEmailAuth,
                      style: FilledButton.styleFrom(
                        backgroundColor: forestGreen,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: _isLoading
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2.5,
                              ),
                            )
                          : Text(
                              _isRegisterMode
                                  ? 'Daftar Sekarang'
                                  : 'Masuk',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                    ),
                  ),

                  const SizedBox(height: 14),

                  Center(
                    child: TextButton(
                      onPressed: _isLoading
                          ? null
                          : () {
                              setState(() {
                                _isRegisterMode = !_isRegisterMode;
                              });
                            },
                      child: Text(
                        _isRegisterMode
                            ? 'Sudah punya akun? Masuk'
                            : 'Belum punya akun? Daftar sekarang',
                        style: const TextStyle(
                          color: forestGreen,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),

                  if (_savedSession != null) ...[
                    const SizedBox(height: 12),
                    _offlineSessionCard(),
                  ],

                  const SizedBox(height: 20),

                  const Text(
                    'SEMIS • Sistem Informasi Silsilah & Pemuliaan Domba',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      color: Color(0xFF94A3B8),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header() {
    return Column(
      children: [
        Container(
          width: 88,
          height: 88,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: forestGreen.withValues(alpha: 0.12),
                blurRadius: 18,
                offset: const Offset(0, 7),
              ),
            ],
          ),
          child: Image.asset(
            'assets/icon_small.jpeg',
            fit: BoxFit.contain,
          ),
        ),
        const SizedBox(height: 14),
        const Text(
          'SEMIS',
          style: TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.w900,
            color: forestGreen,
            letterSpacing: 1.5,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Sistem Informasi Silsilah & Pemuliaan Domba',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            color: Color(0xFF475569),
          ),
        ),
      ],
    );
  }

  Widget _networkBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 11,
        vertical: 7,
      ),
      decoration: BoxDecoration(
        color: _isOnline
            ? const Color(0xFFECFDF5)
            : const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: _isOnline
              ? const Color(0xFFA7F3D0)
              : const Color(0xFFFDE68A),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            _isOnline ? Icons.wifi : Icons.wifi_off,
            size: 15,
            color: _isOnline
                ? const Color(0xFF065F46)
                : const Color(0xFF92400E),
          ),
          const SizedBox(width: 6),
          Text(
            _isOnline ? 'Online' : 'Mode Offline',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: _isOnline
                  ? const Color(0xFF065F46)
                  : const Color(0xFF92400E),
            ),
          ),
        ],
      ),
    );
  }

  Widget _welcomeCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFFE2F9E8),
            Color(0xFFD1FAE5),
          ],
        ),
        borderRadius: BorderRadius.circular(22),
      ),
      child: const Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CLOUD & OFFLINE-FIRST',
                  style: TextStyle(
                    color: forestGreen,
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                SizedBox(height: 8),
                Text(
                  'Kelola data ternak dengan lebih mudah dan terintegrasi.',
                  style: TextStyle(
                    color: forestGreen,
                    fontSize: 15,
                    height: 1.4,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(width: 10),
          Icon(
            Icons.cloud_sync_rounded,
            size: 54,
            color: Color(0xFF86C99B),
          ),
        ],
      ),
    );
  }

  Widget _googleButton() {
    return SizedBox(
      height: 52,
      child: OutlinedButton(
        onPressed: _isLoading ? null : _handleGoogleLogin,
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: const Color(0xFF1E293B),
          side: const BorderSide(
            color: Color(0xFFCBD5E1),
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text(
              'G',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w900,
                color: Color(0xFF4285F4),
              ),
            ),
            const SizedBox(width: 12),
            const Text(
              'Masuk dengan Google',
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _emailForm() {
    return Form(
      key: _formKey,
      child: Column(
        children: [
          if (_isRegisterMode) ...[
            TextFormField(
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              decoration: _inputDecoration(
                'Nama lengkap',
                Icons.person_outline,
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Nama wajib diisi.';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),
          ],

          TextFormField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            decoration: _inputDecoration(
              'Email',
              Icons.email_outlined,
            ),
            validator: _validateEmail,
          ),

          const SizedBox(height: 14),

          TextFormField(
            controller: _passwordController,
            obscureText: _obscurePassword,
            decoration: _inputDecoration(
              'Password',
              Icons.lock_outline,
            ).copyWith(
              suffixIcon: IconButton(
                onPressed: () {
                  setState(() {
                    _obscurePassword = !_obscurePassword;
                  });
                },
                icon: Icon(
                  _obscurePassword
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                ),
              ),
            ),
            validator: _validatePassword,
          ),
        ],
      ),
    );
  }

  InputDecoration _inputDecoration(
    String label,
    IconData icon,
  ) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, color: forestGreen),
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 16,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(
          color: Color(0xFFE2E8F0),
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(
          color: Color(0xFFE2E8F0),
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(
          color: forestGreen,
          width: 1.5,
        ),
      ),
    );
  }

  Widget _offlineSessionCard() {
    final user = _savedSession!;

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: const Color(0xFFF0FDF4),
        borderRadius: BorderRadius.circular(17),
        border: Border.all(
          color: const Color(0xFFBBF7D0),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.offline_bolt_rounded,
                color: forestGreen,
              ),
              SizedBox(width: 8),
              Text(
                'Sesi Tersimpan',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: forestGreen,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            user.name,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            user.email,
            style: const TextStyle(
              color: Color(0xFF64748B),
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _isLoading ? null : _handleOfflineLogin,
              icon: const Icon(Icons.wifi_off_rounded),
              label: const Text('Lanjutkan dalam Mode Offline'),
              style: FilledButton.styleFrom(
                backgroundColor: forestGreen,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
