import 'package:finance_app/core/theme/app_theme.dart';
import 'package:finance_app/presentation/providers/app_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Local 6-digit PIN and/or Fingerprint (Biometric) lock gate wrapping the main app (`F-306`).
class AppLockGate extends ConsumerStatefulWidget {
  const AppLockGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends ConsumerState<AppLockGate> {
  bool _checked = false;
  bool _locked = false;
  bool _pinEnabled = false;
  bool _biometricEnabled = false;
  bool _authenticatingBiometric = false;
  String _enteredPin = '';
  String? _error;

  @override
  void initState() {
    super.initState();
    _checkLock();
  }

  Future<void> _checkLock() async {
    final pinOn = await ref.read(pinLockServiceProvider).isPinEnabled();
    final bioOn = await ref.read(biometricLockServiceProvider).isBiometricEnabled();
    final bioSupported =
        bioOn ? await ref.read(biometricLockServiceProvider).isDeviceSupported() : false;
    final effectiveBio = bioOn && bioSupported;

    if (!mounted) return;
    setState(() {
      _checked = true;
      _pinEnabled = pinOn;
      _biometricEnabled = effectiveBio;
      _locked = pinOn || effectiveBio;
    });

    if (effectiveBio) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _triggerBiometric();
      });
    }
  }

  Future<void> _triggerBiometric() async {
    if (_authenticatingBiometric || !_biometricEnabled) return;
    setState(() {
      _authenticatingBiometric = true;
      _error = null;
    });
    try {
      final ok = await ref.read(biometricLockServiceProvider).authenticate();
      if (!mounted) return;
      if (ok) {
        setState(() {
          _locked = false;
          _enteredPin = '';
          _error = null;
        });
      } else {
        setState(() {
          _error = _pinEnabled
              ? 'Sidik jari dibatalkan. Gunakan sidik jari atau PIN 6 digit.'
              : 'Sidik jari tidak dikenali. Ketuk tombol di bawah untuk coba lagi.';
        });
      }
    } finally {
      if (mounted) setState(() => _authenticatingBiometric = false);
    }
  }

  Future<void> _onDigit(String digit) async {
    if (_enteredPin.length >= 6) return;
    setState(() {
      _enteredPin += digit;
      _error = null;
    });
    if (_enteredPin.length == 6) {
      final ok = await ref.read(pinLockServiceProvider).verifyPin(_enteredPin);
      if (!mounted) return;
      if (ok) {
        setState(() {
          _locked = false;
          _enteredPin = '';
        });
      } else {
        setState(() {
          _enteredPin = '';
          _error = 'PIN salah. Coba lagi.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_checked) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!_locked) {
      return widget.child;
    }

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  _biometricEnabled && !_pinEnabled
                      ? Icons.fingerprint_rounded
                      : Icons.lock_outline,
                  size: 52,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(height: 12),
                Text(
                  'FinSnap Terkunci',
                  style: Theme.of(context)
                      .textTheme
                      .headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Text(
                  _pinEnabled && _biometricEnabled
                      ? 'Gunakan sidik jari atau masukkan 6 digit PIN'
                      : (_pinEnabled
                          ? 'Masukkan 6 digit PIN untuk melanjutkan'
                          : 'Pindai sidik jari untuk membuka FinSnap'),
                  textAlign: TextAlign.center,
                ),
                if (_biometricEnabled) ...[
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    onPressed: _authenticatingBiometric ? null : _triggerBiometric,
                    icon: const Icon(Icons.fingerprint_rounded, size: 20),
                    label: Text(
                      _authenticatingBiometric
                          ? 'Memindai...'
                          : 'Masuk dengan Sidik Jari',
                    ),
                  ),
                ],
                if (_pinEnabled) ...[
                  const SizedBox(height: 22),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(
                      6,
                      (i) => Container(
                        margin: const EdgeInsets.symmetric(horizontal: 6),
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i < _enteredPin.length
                              ? Theme.of(context).colorScheme.primary
                              : Colors.transparent,
                          border: Border.all(
                            color: Theme.of(context).colorScheme.primary,
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppTheme.statusRed, fontSize: 13),
                  ),
                ],
                if (_pinEnabled) ...[
                  const SizedBox(height: 24),
                  _buildPinPad(),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPinPad() {
    Widget btn(String label, VoidCallback onTap) {
      return Padding(
        padding: const EdgeInsets.all(6),
        child: SizedBox(
          width: 72,
          height: 56,
          child: OutlinedButton(
            onPressed: onTap,
            child: Text(
              label,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            btn('1', () => _onDigit('1')),
            btn('2', () => _onDigit('2')),
            btn('3', () => _onDigit('3')),
          ],
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            btn('4', () => _onDigit('4')),
            btn('5', () => _onDigit('5')),
            btn('6', () => _onDigit('6')),
          ],
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            btn('7', () => _onDigit('7')),
            btn('8', () => _onDigit('8')),
            btn('9', () => _onDigit('9')),
          ],
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(width: 84),
            btn('0', () => _onDigit('0')),
            btn('⌫', () {
              if (_enteredPin.isEmpty) return;
              setState(
                () => _enteredPin = _enteredPin.substring(0, _enteredPin.length - 1),
              );
            }),
          ],
        ),
      ],
    );
  }
}
