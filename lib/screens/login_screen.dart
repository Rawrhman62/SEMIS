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

    _authService.isOnlineNotifier.addListener(_onConnectivityChanged);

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
    _authService.isOnlineNotifier.removeListener(_onConnectivityChanged);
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

  Future<void> _handleOfflineLogin() async {
    if (_isLoading) return;
    setState(() => _isLoading = true);

    try {
      final result = await _authService.signInOffline();
      if (!mounted) return;
      await _handleAuthResult(result);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleAuthResult(AuthResult result) async {
    if (!mounted) return;

    if (result.isSuccess) {
      _showMessage(result.message, isError: false);
      // Navigasi ke MainShell via callback di main.dart
      widget.onLogin();
      return;
    }

    if (result.status == AuthStatus.cancelled) {
      _showMessage(result.message, isError: false);
      return;
    }

    _showMessage(result.message, isError: true);
  }

  void _showMessage(String message, {bool isError = false, bool isWarning = false}) {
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
    if (email.isEmpty) return 'Email wajib diisi.';
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      return 'Format email tidak valid.';
    }
    return null;
  }

  String? _validatePassword(String? value) {
    if (value == null || value.isEmpty) return 'Password wajib diisi.';
    if (value.length < 6) return 'Password minimal 6 karakter.';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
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
                    _isRegisterMode ? 'Buat Akun SEMIS' : 'Selamat Datang',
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
                  const SizedBox(height: 24),
                  _divider(),
                  const SizedBox(height: 24),
                  _formFields(),
                  const SizedBox(height: 20),
                  _submitButton(),
                  const SizedBox(height: 16),
                  _toggleModeButton(),
                  if (_savedSession != null && !_isRegisterMode) ...[
                    const SizedBox(height: 24),
                    _savedSessionCard(_savedSession!),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ─── WIDGET BUILDERS ───────────────────────────────────────────────────────

  Widget _networkBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: _isOnline ? const Color(0xFFDCFCE7) : const Color(0xFFFEF3C7),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: _isOnline ? const Color(0xFF86EFAC) : const Color(0xFFFCD34D),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            _isOnline ? Icons.cloud_done_rounded : Icons.cloud_off_rounded,
            size: 14,
            color: _isOnline ? const Color(0xFF16A34A) : const Color(0xFFD97706),
          ),
          const SizedBox(width: 6),
          Text(
            _isOnline ? 'Online' : 'Offline',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: _isOnline ? const Color(0xFF15803D) : const Color(0xFFB45309),
            ),
          ),
        ],
      ),
    );
  }

  Widget _header() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: const Color(0xFFDCFCE7),
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: forestGreen.withValues(alpha: 0.15),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Image.asset(
              'assets/icon_small.jpeg',
              fit: BoxFit.contain,
              errorBuilder: (context, error, stackTrace) => const Icon(
                Icons.pets,
                color: forestGreen,
                size: 28,
              ),
            ),
          ),
        ),
        const SizedBox(width: 16),
        const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'SEMIS',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w900,
                color: forestGreen,
                letterSpacing: 1.0,
              ),
            ),
            Text(
              'Sistem Informasi Silsilah & Pemuliaan Domba',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: Color(0xFF64748B),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _welcomeCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: const BoxDecoration(
              color: Color(0xFFEFF6FF),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.agriculture_rounded, color: Color(0xFF2563EB), size: 22),
          ),
          const SizedBox(width: 14),
          const Expanded(
            child: Text(
              'Kelola data domba, silsilah, dan rekam medis langsung dari genggaman Anda.',
              style: TextStyle(fontSize: 12.5, color: Color(0xFF475569), height: 1.4),
            ),
          ),
        ],
      ),
    );
  }

  Widget _googleButton() {
    return OutlinedButton(
      onPressed: _isLoading ? null : _handleGoogleLogin,
      style: OutlinedButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF1E293B),
        minimumSize: const Size.fromHeight(50),
        side: const BorderSide(color: Color(0xFFCBD5E1)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      child: _isLoading
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Image.network(
                  'https://upload.wikimedia.org/wikipedia/commons/5/53/Google_%22G%22_Logo.svg',
                  height: 20,
                  errorBuilder: (context, error, stackTrace) =>
                      const Icon(Icons.g_mobiledata, color: Color(0xFF4285F4), size: 24),
                ),
                const SizedBox(width: 10),
                const Text(
                  'Masuk dengan Google',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
              ],
            ),
    );
  }

  Widget _divider() {
    return const Row(
      children: [
        Expanded(child: Divider(color: Color(0xFFE2E8F0))),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            'ATAU DENGAN EMAIL',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.bold,
              color: Color(0xFF94A3B8),
              letterSpacing: 0.5,
            ),
          ),
        ),
        Expanded(child: Divider(color: Color(0xFFE2E8F0))),
      ],
    );
  }

  Widget _formFields() {
    return Form(
      key: _formKey,
      child: Column(
        children: [
          if (_isRegisterMode) ...[
            TextFormField(
              controller: _nameController,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Nama lengkap',
                prefixIcon: Icon(Icons.person_outline),
              ),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Nama wajib diisi.' : null,
            ),
            const SizedBox(height: 16),
          ],
          TextFormField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            validator: _validateEmail,
            decoration: const InputDecoration(
              labelText: 'Email',
              prefixIcon: Icon(Icons.email_outlined),
            ),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _passwordController,
            obscureText: _obscurePassword,
            validator: _validatePassword,
            decoration: InputDecoration(
              labelText: 'Password',
              prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(
                icon: Icon(
                  _obscurePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                  color: const Color(0xFF94A3B8),
                ),
                onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _submitButton() {
    return ElevatedButton(
      onPressed: _isLoading ? null : _handleEmailAuth,
      style: ElevatedButton.styleFrom(
        backgroundColor: forestGreen,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      child: _isLoading
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
            )
          : Text(
              _isRegisterMode ? 'Daftar Sekarang' : 'Masuk',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
    );
  }

  Widget _toggleModeButton() {
    return Center(
      child: TextButton(
        onPressed: _isLoading
            ? null
            : () {
                setState(() {
                  _isRegisterMode = !_isRegisterMode;
                  _formKey.currentState?.reset();
                });
              },
        child: Text(
          _isRegisterMode
              ? 'Sudah punya akun? Masuk di sini'
              : 'Belum punya akun? Daftar sekarang',
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: forestGreen,
          ),
        ),
      ),
    );
  }

  Widget _savedSessionCard(AuthUser session) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF0FDF4),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFBBF7D0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(Icons.history_rounded, color: Color(0xFF16A34A), size: 18),
              SizedBox(width: 8),
              Text(
                'Sesi Tersimpan',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: Color(0xFF14532D),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            session.name,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 14,
              color: Color(0xFF0F172A),
            ),
          ),
          Text(
            session.email,
            style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
          ),
          const SizedBox(height: 14),
          ElevatedButton.icon(
            onPressed: _isLoading ? null : _handleOfflineLogin,
            icon: const Icon(Icons.wifi_off_rounded, size: 16),
            label: const Text('Lanjutkan dalam Mode Offline'),
            style: ElevatedButton.styleFrom(
              backgroundColor: forestGreen,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ],
      ),
    );
  }
}