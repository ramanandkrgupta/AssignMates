/// The 10 digits of an Indian mobile number, or null if it is not one.
String? normalizePhone(String text) {
  final digits = text.replaceAll(RegExp('[^0-9]'), '').replaceFirst(RegExp(r'^(0|91)(?=[0-9]{10}$)'), '');
  return RegExp(r'^[6-9][0-9]{9}$').hasMatch(digits) && !RegExp(r'^(\d)\1{9}$').hasMatch(digits) ? digits : null;
}
