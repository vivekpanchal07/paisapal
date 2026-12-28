/// Makes a bank message safer to copy as a sample. Pure Dart.
library;

/// Every digit becomes 1 and the name in an email or UPI ID becomes "name", so
/// the wording and layout stay but amounts, accounts and references do not.
/// Names of people and shops are still there.
String hideNumbers(String message) => message
    .replaceAll(RegExp(r'[\w.+\-]+@'), 'name@')
    .replaceAll(RegExp(r'\d'), '1');
