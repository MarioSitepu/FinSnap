/// Pure-Dart integer arithmetic calculator for quick Rupiah entry (`F-303`).
class MiniCalculator {
  MiniCalculator({int initialValue = 0}) {
    setValue(initialValue);
  }

  static const int _maxAmount = 999999999999; // 999 billion Rupiah safety cap

  int? _leftOperand;
  String? _operator;
  String _currentInput = '0';
  bool _awaitingRightOperand = false;

  /// Evaluates any pending operation for preview/commit and returns non-negative IDR.
  int get currentValue {
    final right = int.tryParse(_currentInput) ?? 0;
    if (_leftOperand != null && _operator != null && !_awaitingRightOperand) {
      return _compute(_leftOperand!, _operator!, right);
    }
    if (_leftOperand != null && _awaitingRightOperand) {
      return _leftOperand!;
    }
    return right < 0 ? 0 : right;
  }

  /// Human-readable active expression for the keypad display.
  String get expression {
    if (_leftOperand != null && _operator != null) {
      if (_awaitingRightOperand) {
        return '$_leftOperand $_operator';
      }
      return '$_leftOperand $_operator $_currentInput';
    }
    return _currentInput;
  }

  bool get hasPendingOperator => _operator != null;

  void setValue(int value) {
    final safe = value < 0 ? 0 : (value > _maxAmount ? _maxAmount : value);
    _leftOperand = null;
    _operator = null;
    _awaitingRightOperand = false;
    _currentInput = safe.toString();
  }

  void inputDigit(String digit) {
    if (digit.length != 1 || digit.codeUnitAt(0) < 48 || digit.codeUnitAt(0) > 57) {
      return;
    }
    if (_awaitingRightOperand) {
      _currentInput = digit;
      _awaitingRightOperand = false;
      return;
    }
    final next = _currentInput == '0' ? digit : '$_currentInput$digit';
    final parsed = int.tryParse(next);
    if (parsed != null && parsed <= _maxAmount) {
      _currentInput = next;
    }
  }

  void inputTripleZero() {
    if (_awaitingRightOperand) {
      _currentInput = '0';
      _awaitingRightOperand = false;
      return;
    }
    if (_currentInput == '0') return;
    final next = '${_currentInput}000';
    final parsed = int.tryParse(next);
    if (parsed != null && parsed <= _maxAmount) {
      _currentInput = next;
    }
  }

  void inputOperator(String op) {
    final normalized = switch (op) {
      '+' || '-' || '×' || '÷' => op,
      '*' || 'x' || 'X' => '×',
      '/' => '÷',
      _ => null,
    };
    if (normalized == null) return;

    if (_leftOperand != null && _operator != null && !_awaitingRightOperand) {
      final result = _compute(
        _leftOperand!,
        _operator!,
        int.tryParse(_currentInput) ?? 0,
      );
      _leftOperand = result;
      _currentInput = result.toString();
    } else {
      _leftOperand ??= int.tryParse(_currentInput) ?? 0;
    }

    _operator = normalized;
    _awaitingRightOperand = true;
  }

  void evaluate() {
    if (_leftOperand == null || _operator == null) return;
    if (_awaitingRightOperand) {
      setValue(_leftOperand!);
      return;
    }
    final right = int.tryParse(_currentInput) ?? 0;
    final result = _compute(_leftOperand!, _operator!, right);
    setValue(result);
  }

  void backspace() {
    if (_awaitingRightOperand) {
      _operator = null;
      _awaitingRightOperand = false;
      _currentInput = (_leftOperand ?? 0).toString();
      _leftOperand = null;
      return;
    }
    if (_currentInput.length <= 1) {
      _currentInput = '0';
    } else {
      _currentInput = _currentInput.substring(0, _currentInput.length - 1);
    }
  }

  void clear() {
    setValue(0);
  }

  int _compute(int left, String op, int right) {
    final raw = switch (op) {
      '+' => left + right,
      '-' => left - right,
      '×' => left * right,
      '÷' => right == 0 ? 0 : left ~/ right,
      _ => right,
    };
    if (raw < 0) return 0;
    if (raw > _maxAmount) return _maxAmount;
    return raw;
  }
}
