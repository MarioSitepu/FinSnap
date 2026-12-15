import 'package:finance_app/core/theme/app_theme.dart';
import 'package:finance_app/presentation/providers/app_providers.dart';
import 'package:finance_app/presentation/widgets/finsnap_illustrations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({
    super.key,
    this.isLaunchGate = false,
  });

  final bool isLaunchGate;

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _isRegister = false;
  bool _obscurePassword = true;
  bool _submitting = false;
  String? _statusMessage;
  bool _isError = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final authService = ref.watch(cloudAuthServiceProvider);

    return Scaffold(
      appBar: widget.isLaunchGate
          ? null
          : AppBar(
              title: Text(_isRegister ? 'Daftar Akun Cloud' : 'Masuk Akun Cloud'),
            ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: FinSnapBrandMark(size: 40),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    _isRegister
                        ? 'Buat akun FinSnap Cloud'
                        : 'Selamat datang kembali',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _isRegister
                        ? 'Daftar sekali, tetap bisa dipakai offline kapan saja.'
                        : 'Masuk dengan email dan kata sandi akun FinSnap Anda.',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 20),
                  SegmentedButton<bool>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: false, label: Text('Masuk')),
                      ButtonSegment(value: true, label: Text('Daftar')),
                    ],
                    selected: {_isRegister},
                    onSelectionChanged: (sel) => setState(() {
                      _isRegister = sel.first;
                      _statusMessage = null;
                    }),
                  ),
                  const SizedBox(height: 16),
                  if (!authService.isConfigured) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.statusYellow.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppTheme.statusYellow.withValues(alpha: 0.5),
                        ),
                      ),
                      child: Text(
                        'Supabase URL & Publishable Key belum diisi di .env.local.json. '
                        'Tambahkan FINSNAP_SUPABASE_URL dan FINSNAP_SUPABASE_PUBLISHABLE_KEY untuk mengaktifkan login cloud.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  if (_isRegister) ...[
                    TextField(
                      controller: _nameCtrl,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Nama Lengkap',
                        hintText: 'Contoh: Mario Sitepu',
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextField(
                    controller: _emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'Email',
                      hintText: 'nama@email.com',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _passwordCtrl,
                    obscureText: _obscurePassword,
                    decoration: InputDecoration(
                      labelText: 'Kata Sandi',
                      hintText: 'Minimal 6 karakter',
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscurePassword
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          size: 19,
                        ),
                        onPressed: () =>
                            setState(() => _obscurePassword = !_obscurePassword),
                      ),
                    ),
                    onSubmitted: (_) => _submit(),
                  ),
                  if (!_isRegister)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: _submitting ? null : _forgotPassword,
                        child: const Text('Lupa kata sandi?'),
                      ),
                    )
                  else
                    const SizedBox(height: 16),
                  if (_statusMessage != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: (_isError ? AppTheme.statusRed : AppTheme.statusGreen)
                            .withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        _statusMessage!,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: _isError ? AppTheme.statusRed : AppTheme.statusGreen,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  SizedBox(
                    height: 46,
                    child: FilledButton(
                      onPressed: _submitting ? null : _submit,
                      child: _submitting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(_isRegister ? 'Buat Akun' : 'Masuk'),
                    ),
                  ),
                  if (widget.isLaunchGate) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 44,
                      child: OutlinedButton(
                        onPressed: _submitting
                            ? null
                            : () => ref
                                .read(authSkippedProvider.notifier)
                                .skipToOffline(),
                        child: const Text('Lanjut Tanpa Akun (Mode Offline)'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _submit() async {
    final email = _emailCtrl.text.trim();
    final password = _passwordCtrl.text;
    if (email.isEmpty || !email.contains('@')) {
      setState(() {
        _isError = true;
        _statusMessage = 'Masukkan alamat email yang valid.';
      });
      return;
    }
    if (password.length < 6) {
      setState(() {
        _isError = true;
        _statusMessage = 'Kata sandi minimal 6 karakter.';
      });
      return;
    }

    setState(() {
      _submitting = true;
      _statusMessage = null;
    });
    try {
      final notifier = ref.read(authSessionProvider.notifier);
      final res = _isRegister
          ? await notifier.signUp(
              email: email,
              password: password,
              fullName: _nameCtrl.text.trim(),
            )
          : await notifier.signIn(email: email, password: password);

      if (!mounted) return;
      if (res.session != null) {
        if (!widget.isLaunchGate) {
          Navigator.of(context).pop(true);
        }
        return;
      }
      setState(() {
        _isError = !res.requiresEmailVerification;
        _statusMessage = res.message ?? 'Gagal memproses login.';
      });
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _forgotPassword() async {
    final email = _emailCtrl.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      setState(() {
        _isError = true;
        _statusMessage = 'Isi email Anda terlebih dahulu untuk reset kata sandi.';
      });
      return;
    }
    setState(() {
      _submitting = true;
      _statusMessage = null;
    });
    try {
      final err = await ref.read(cloudAuthServiceProvider).sendPasswordReset(email);
      if (!mounted) return;
      setState(() {
        _isError = err != null;
        _statusMessage = err ??
            'Tautan reset kata sandi sudah dikirim ke $email. Cek kotak masuk Anda.';
      });
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }
}
