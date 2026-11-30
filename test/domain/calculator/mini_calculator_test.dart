import 'package:finance_app/domain/calculator/mini_calculator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('MiniCalculator', () {
    test('evaluates addition, subtraction, multiplication, and division', () {
      final calc = MiniCalculator();
      for (final ch in ['1', '5']) {
        calc.inputDigit(ch);
      }
      calc.inputTripleZero();
      calc.inputOperator('+');
      calc.inputDigit('8');
      calc.inputTripleZero();
      calc.evaluate();
      expect(calc.currentValue, equals(23000));

      calc.inputOperator('-');
      calc.inputDigit('3');
      calc.inputTripleZero();
      calc.evaluate();
      expect(calc.currentValue, equals(20000));

      calc.inputOperator('×');
      calc.inputDigit('3');
      calc.evaluate();
      expect(calc.currentValue, equals(60000));

      calc.inputOperator('÷');
      calc.inputDigit('4');
      calc.evaluate();
      expect(calc.currentValue, equals(15000));
    });

    test('chains operations automatically and replaces consecutive operators', () {
      final calc = MiniCalculator();
      calc.inputDigit('1');
      calc.inputTripleZero();
      calc.inputOperator('+');
      calc.inputOperator('-'); // replaces '+'
      calc.inputDigit('4');
      calc.inputDigit('0');
      calc.inputDigit('0');
      calc.inputOperator('+'); // evaluates 1000 - 400 = 600
      expect(calc.currentValue, equals(600));
      calc.inputDigit('2');
      calc.inputDigit('0');
      calc.inputDigit('0');
      calc.evaluate();
      expect(calc.currentValue, equals(800));
    });

    test('guards against division by zero and clamps negative results to zero', () {
      final calc = MiniCalculator(initialValue: 50000);
      calc.inputOperator('÷');
      calc.inputDigit('0');
      calc.evaluate();
      expect(calc.currentValue, equals(0));

      calc.setValue(10000);
      calc.inputOperator('-');
      calc.inputDigit('2');
      calc.inputDigit('5');
      calc.inputTripleZero();
      calc.evaluate();
      expect(calc.currentValue, equals(0));
    });

    test('supports backspace and clear cleanly', () {
      final calc = MiniCalculator();
      calc.inputDigit('2');
      calc.inputDigit('5');
      calc.inputTripleZero();
      expect(calc.currentValue, equals(25000));
      calc.backspace();
      expect(calc.currentValue, equals(2500));
      calc.clear();
      expect(calc.currentValue, equals(0));
      expect(calc.expression, equals('0'));
    });

    test('drops dangling operator instead of self-operating on evaluate', () {
      final calc = MiniCalculator(initialValue: 15000);
      calc.inputOperator('+');
      expect(calc.currentValue, equals(15000));
      calc.evaluate();
      expect(calc.currentValue, equals(15000));
      expect(calc.hasPendingOperator, isFalse);
    });
  });
}
