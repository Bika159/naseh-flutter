import 'package:intl/intl.dart';

String formatDate(DateTime date) {
  // Global standard: Day/Month/Year
  return DateFormat('dd/MM/yyyy').format(date);
}

String formatMonthYear(DateTime date) {
  return DateFormat('MM/yyyy').format(date);
}

String formatDayMonth(DateTime date) {
  return DateFormat('dd/MM').format(date);
}
