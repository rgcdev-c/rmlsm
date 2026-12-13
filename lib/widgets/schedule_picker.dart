import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class SchedulePickerValue {
  static const dayOrder = ['M', 'T', 'W', 'Th', 'F', 'S'];
  static const dayLabels = {
    'M': 'Mon',
    'T': 'Tue',
    'W': 'Wed',
    'Th': 'Thu',
    'F': 'Fri',
    'S': 'Sat',
  };
  // 7:00 AM (420) to 9:00 PM (1260) in 30-minute steps.
  static final timeSlots = [for (var m = 420; m <= 1260; m += 30) m];

  bool hasLec;
  final Set<String> lecDays;
  int lecStart;
  int lecEnd;

  bool hasLab;
  final Set<String> labDays;
  int labStart;
  int labEnd;

  SchedulePickerValue({
    this.hasLec = true,
    Set<String>? lecDays,
    this.lecStart = 540, // 9:00 AM
    this.lecEnd = 630, // 10:30 AM
    this.hasLab = false,
    Set<String>? labDays,
    this.labStart = 780, // 1:00 PM
    this.labEnd = 870, // 2:30 PM
  })  : lecDays = lecDays ?? {'M', 'W'},
        labDays = labDays ?? {'T', 'Th'};

  /// Parses "LEC: MW 9:00 AM - 10:30 AM | LAB: F 6:00 PM - 9:00 PM" back into the
  /// picker. A part that cannot be parsed keeps its defaults.
  factory SchedulePickerValue.fromSchedule(String schedule) {
    final value = SchedulePickerValue(hasLab: schedule.toUpperCase().contains('LAB:'));
    for (final part in schedule.split('|')) {
      final text = part.trim();
      final upper = text.toUpperCase();
      final isLab = upper.startsWith('LAB:');
      final isLec = upper.startsWith('LEC:');
      if (!isLab && !isLec) continue;
      final match = RegExp(r'^([A-Za-z]+)\s+(.+?)\s*-\s*(.+)$')
          .firstMatch(text.substring(4).trim());
      if (match == null) continue;
      final days = _parseDays(match.group(1)!);
      final start = _parseTime(match.group(2)!);
      final end = _parseTime(match.group(3)!);
      if (days.isEmpty || start == null || end == null) continue;
      if (isLab) {
        value.hasLab = true;
        value.labDays
          ..clear()
          ..addAll(days);
        value.labStart = start;
        value.labEnd = end;
      } else {
        value.hasLec = true;
        value.lecDays
          ..clear()
          ..addAll(days);
        value.lecStart = start;
        value.lecEnd = end;
      }
    }
    return value;
  }

  static Set<String> _parseDays(String raw) {
    final text = raw.replaceAll(RegExp(r'[,\s]'), '');
    final days = <String>{};
    for (var i = 0; i < text.length; i++) {
      if (i + 1 < text.length && text.substring(i, i + 2).toLowerCase() == 'th') {
        days.add('Th');
        i++;
      } else {
        final day = text[i].toUpperCase();
        if (dayOrder.contains(day)) days.add(day);
      }
    }
    return days;
  }

  static int? _parseTime(String raw) {
    final match = RegExp(r'^(\d{1,2}):(\d{2})\s*([AaPp][Mm])$').firstMatch(raw.trim());
    if (match == null) return null;
    var hour = int.parse(match.group(1)!);
    final minute = int.parse(match.group(2)!);
    if (hour == 12) hour = 0;
    if (match.group(3)!.toUpperCase() == 'PM') hour += 12;
    return hour * 60 + minute;
  }

  static String formatTime(int totalMinutes) {
    final hour24 = totalMinutes ~/ 60;
    final minute = totalMinutes % 60;
    final period = hour24 >= 12 ? 'PM' : 'AM';
    final hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12;
    return '$hour12:${minute.toString().padLeft(2, '0')} $period';
  }

  String? validate() {
    if (!hasLec && !hasLab) return 'Turn on at least LEC or LAB schedule.';
    if (hasLec && (lecDays.isEmpty || lecEnd <= lecStart)) {
      return 'Pick at least 1 LEC day and an end time after start time.';
    }
    if (hasLab && (labDays.isEmpty || labEnd <= labStart)) {
      return 'Pick at least 1 LAB day and an end time after start time.';
    }
    return null;
  }

  String format() {
    String part(String label, Set<String> days, int start, int end) {
      final ordered = dayOrder.where(days.contains).join();
      return '$label: $ordered ${formatTime(start)} - ${formatTime(end)}';
    }

    return [
      if (hasLec) part('LEC', lecDays, lecStart, lecEnd),
      if (hasLab) part('LAB', labDays, labStart, labEnd),
    ].join(' | ');
  }
}

class SchedulePickerWidget extends StatelessWidget {
  final SchedulePickerValue value;
  final VoidCallback onChanged;
  final bool enabled;

  const SchedulePickerWidget({
    Key? key,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildBlock(
          label: 'LEC',
          isOn: value.hasLec,
          onToggle: (v) {
            value.hasLec = v;
            onChanged();
          },
          days: value.lecDays,
          start: value.lecStart,
          end: value.lecEnd,
          onStartChanged: (v) {
            value.lecStart = v;
            if (value.lecEnd <= v) value.lecEnd = (v + 90).clamp(450, 1260);
            onChanged();
          },
          onEndChanged: (v) {
            value.lecEnd = v;
            onChanged();
          },
        ),
        const SizedBox(height: 8),
        _buildBlock(
          label: 'LAB',
          isOn: value.hasLab,
          onToggle: (v) {
            value.hasLab = v;
            onChanged();
          },
          days: value.labDays,
          start: value.labStart,
          end: value.labEnd,
          onStartChanged: (v) {
            value.labStart = v;
            if (value.labEnd <= v) value.labEnd = (v + 90).clamp(450, 1260);
            onChanged();
          },
          onEndChanged: (v) {
            value.labEnd = v;
            onChanged();
          },
        ),
      ],
    );
  }

  Widget _buildBlock({
    required String label,
    required bool isOn,
    required ValueChanged<bool> onToggle,
    required Set<String> days,
    required int start,
    required int end,
    required ValueChanged<int> onStartChanged,
    required ValueChanged<int> onEndChanged,
  }) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '$label Schedule',
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF0F172A),
                ),
              ),
              Switch(
                value: isOn,
                onChanged: enabled ? onToggle : null,
              ),
            ],
          ),
          if (isOn) ...[
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: SchedulePickerValue.dayOrder.map((code) {
                final selected = days.contains(code);
                return FilterChip(
                  label: Text(SchedulePickerValue.dayLabels[code]!),
                  selected: selected,
                  showCheckmark: false,
                  visualDensity: VisualDensity.compact,
                  selectedColor: const Color(0xFFFEF2F2),
                  labelStyle: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: selected ? const Color(0xFF9E0B0F) : const Color(0xFF475569),
                  ),
                  onSelected: enabled
                      ? (isSel) {
                          if (isSel) {
                            days.add(code);
                          } else {
                            days.remove(code);
                          }
                          onChanged();
                        }
                      : null,
                );
              }).toList(),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<int>(
                    value: start,
                    decoration: const InputDecoration(labelText: 'Start Time'),
                    items: SchedulePickerValue.timeSlots
                        .map((m) => DropdownMenuItem(
                              value: m,
                              child: Text(SchedulePickerValue.formatTime(m)),
                            ))
                        .toList(),
                    onChanged: enabled ? (v) { if (v != null) onStartChanged(v); } : null,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<int>(
                    value: end,
                    decoration: const InputDecoration(labelText: 'End Time'),
                    items: SchedulePickerValue.timeSlots
                        .map((m) => DropdownMenuItem(
                              value: m,
                              child: Text(SchedulePickerValue.formatTime(m)),
                            ))
                        .toList(),
                    onChanged: enabled ? (v) { if (v != null) onEndChanged(v); } : null,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
