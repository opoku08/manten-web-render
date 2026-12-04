import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/form_field_spec.dart';
import '../../models/api_exception.dart';
import '../../theme/app_theme.dart';

export '../../models/form_field_spec.dart';

class SectionHeading extends StatelessWidget {
  const SectionHeading({super.key, required this.title, this.subtitle});
  final String title;
  final String? subtitle;
  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        if (subtitle != null) ...[
          const SizedBox(height: 3),
          Text(subtitle!, style: const TextStyle(fontSize: 12))
        ],
      ]);
}

class MetricCard extends StatelessWidget {
  const MetricCard(
      {super.key,
      required this.label,
      required this.value,
      required this.icon,
      required this.color,
      this.onTap});
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        child: Card(
            clipBehavior: Clip.antiAlias,
            child: InkWell(
                onTap: onTap,
                child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(icon,
                              color: Theme.of(context).brightness ==
                                      Brightness.dark
                                  ? Color.lerp(color, Colors.white, .5)
                                  : color,
                              size: 23),
                          const SizedBox(height: 12),
                          Text(value,
                              style: const TextStyle(
                                  fontSize: 25, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 3),
                          Text(label, style: const TextStyle(fontSize: 12)),
                        ])))),
      );
}

class QuickAction extends StatelessWidget {
  const QuickAction(
      {super.key,
      required this.title,
      required this.description,
      required this.icon,
      required this.onTap});
  final String title;
  final String description;
  final IconData icon;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Card(
            child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                              color: const Color(0xFFDDEFE4),
                              borderRadius: BorderRadius.circular(12)),
                          child: Icon(icon, color: primaryBlue)),
                      Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800)),
                            const SizedBox(height: 4),
                            Text(description,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 11)),
                          ]),
                    ]))),
      );
}

class MenuTile extends StatelessWidget {
  const MenuTile(
      {super.key,
      required this.icon,
      required this.title,
      required this.subtitle,
      required this.onTap});
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Card(
          child: ListTile(
        leading: CircleAvatar(
            backgroundColor: const Color(0xFFDDEFE4),
            child: Icon(icon, color: primaryBlue)),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      )));
}

class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.text});
  final String text;
  @override
  Widget build(BuildContext context) {
    Color color = primaryBlue;
    if (text.toLowerCase().contains('operativa') ||
        text.toLowerCase().contains('realizado') ||
        text.toLowerCase().contains('comprado') ||
        text.toLowerCase() == 'finalizada') {
      color = const Color(0xFF1C8565);
    }
    if (text.toLowerCase().contains('detenida') ||
        text.toLowerCase().contains('pendiente') ||
        text.toLowerCase().contains('mantenimiento')) {
      color = const Color(0xFFB45E12);
    }
    if (Theme.of(context).brightness == Brightness.dark) {
      color = Color.lerp(color, Colors.white, .52)!;
    }
    return Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
            color: color.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(30)),
        child: Text(text,
            style: TextStyle(
                fontSize: 10, fontWeight: FontWeight.w700, color: color)));
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.text});
  final String text;
  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(14),
          border:
              Border.all(color: Theme.of(context).colorScheme.outlineVariant)),
      child: Column(children: [
        const Icon(Icons.inbox_outlined, size: 34),
        const SizedBox(height: 8),
        Text(text,
            textAlign: TextAlign.center,
            style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant))
      ]));
}

Future<bool> executeStoreAction(
    BuildContext context, Future<void> Function() action) async {
  try {
    await action();
    return true;
  } catch (error) {
    if (context.mounted) await showInfo(context, formatApiError(error));
    return false;
  }
}

typedef RecordLeadingFields = Widget Function(
  void Function(String key, Object? value) setValue,
);

Future<Map<String, dynamic>?> showRecordDialog(BuildContext context,
    {required String title,
    required List<FormFieldSpec> fields,
    Map<String, dynamic>? initial,
    RecordLeadingFields? leadingFields,
    bool Function(Map<String, Object?>)? canSave}) {
  return showDialog<Map<String, dynamic>>(
    context: context,
    barrierDismissible: false,
    builder: (context) => RecordDialog(
        title: title,
        fields: fields,
        initial: initial ?? const {},
        leadingFields: leadingFields,
        canSave: canSave),
  );
}

class RecordDialog extends StatefulWidget {
  const RecordDialog(
      {super.key,
      required this.title,
      required this.fields,
      required this.initial,
      this.leadingFields,
      this.canSave});
  final String title;
  final List<FormFieldSpec> fields;
  final Map<String, dynamic> initial;
  final RecordLeadingFields? leadingFields;
  final bool Function(Map<String, Object?>)? canSave;
  @override
  State<RecordDialog> createState() => _RecordDialogState();
}

class _RecordDialogState extends State<RecordDialog> {
  final _formKey = GlobalKey<FormState>();
  final Map<String, TextEditingController> _controllers = {};
  final Map<String, String?> _values = {};
  final Map<String, Object?> _additionalValues = {};

  bool get _canSave => widget.canSave?.call(_additionalValues) ?? true;

  void _setAdditionalValue(String key, Object? value) {
    if (widget.canSave == null) {
      _additionalValues[key] = value;
    } else {
      setState(() => _additionalValues[key] = value);
    }
  }

  @override
  void initState() {
    super.initState();
    for (final field in widget.fields) {
      final raw =
          widget.initial[field.keyName]?.toString() ?? field.initial ?? '';
      if (field.type == FieldType.dropdown) {
        _values[field.keyName] = field.options.containsKey(raw)
            ? raw
            : field.options.containsKey(field.initial)
                ? field.initial
                : null;
      } else {
        _controllers[field.keyName] =
            TextEditingController(text: raw == 'null' ? '' : raw);
      }
    }
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _save() {
    if (!_canSave || !_formKey.currentState!.validate()) return;
    final result = <String, dynamic>{..._additionalValues};
    for (final field in widget.fields) {
      if (field.readOnly) continue;
      if (field.type == FieldType.dropdown) {
        result[field.keyName] = _values[field.keyName];
      } else if (field.type == FieldType.number) {
        final text = _controllers[field.keyName]!.text.trim();
        result[field.keyName] =
            int.tryParse(text) ?? double.tryParse(text) ?? 0;
      } else {
        final text = _controllers[field.keyName]!.text;
        result[field.keyName] =
            field.keyName == 'password' ? text : text.trim();
      }
    }
    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title,
            style: const TextStyle(fontWeight: FontWeight.w800)),
        content: SizedBox(
          width: 460,
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (widget.leadingFields case final build?)
                  build(_setAdditionalValue),
                for (final field in widget.fields) ...[
                  const SizedBox(height: 10),
                  if (field.type == FieldType.dropdown)
                    DropdownButtonFormField<String>(
                      initialValue: _values[field.keyName],
                      isExpanded: true,
                      decoration: InputDecoration(labelText: field.label),
                      items: field.options.entries
                          .map((entry) => DropdownMenuItem<String>(
                              value: entry.key,
                              child: Text(entry.value,
                                  overflow: TextOverflow.ellipsis)))
                          .toList(),
                      onChanged: (value) =>
                          setState(() => _values[field.keyName] = value),
                      validator: field.required
                          ? (value) => (value == null || value.isEmpty)
                              ? 'Selecciona ${field.label.toLowerCase()}'
                              : null
                          : null,
                    )
                  else
                    TextFormField(
                      controller: _controllers[field.keyName],
                      readOnly: field.readOnly,
                      maxLength: field.maxLength,
                      obscureText: field.keyName == 'password',
                      autocorrect: field.keyName != 'password',
                      enableSuggestions: field.keyName != 'password',
                      keyboardType: field.type == FieldType.number
                          ? const TextInputType.numberWithOptions(decimal: true)
                          : TextInputType.text,
                      inputFormatters: field.type == FieldType.number
                          ? [
                              FilteringTextInputFormatter.allow(
                                  RegExp(r'[0-9.]'))
                            ]
                          : null,
                      decoration: InputDecoration(
                        labelText: field.label,
                        suffixIcon: field.noFutureDate
                            ? IconButton(
                                tooltip: 'Elegir fecha',
                                icon: const Icon(Icons.calendar_today_outlined),
                                onPressed: () async {
                                  final controller =
                                      _controllers[field.keyName]!;
                                  final first = DateTime(2000);
                                  final last = DateTime.parse(limaTodayText());
                                  final parsed =
                                      DateTime.tryParse(controller.text);
                                  final initial = parsed != null &&
                                          !parsed.isBefore(first) &&
                                          !parsed.isAfter(last)
                                      ? parsed
                                      : last;
                                  final selected = await showDatePicker(
                                      context: context,
                                      firstDate: first,
                                      lastDate: last,
                                      initialDate: initial);
                                  if (mounted && selected != null)
                                    controller.text = selected
                                        .toIso8601String()
                                        .split('T')
                                        .first;
                                },
                              )
                            : null,
                      ),
                      validator: (value) {
                        final text = value?.trim() ?? '';
                        if (field.required && text.isEmpty) {
                          return 'Completa ${field.label.toLowerCase()}';
                        }
                        if (field.noFutureDate) {
                          final parsed = DateTime.tryParse(text);
                          if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(text) ||
                              parsed == null ||
                              parsed.toIso8601String().split('T').first !=
                                  text) {
                            return 'Ingresa una fecha válida en formato AAAA-MM-DD';
                          }
                          if (text.compareTo('2000-01-01') < 0) {
                            return 'Elige una fecha del año 2000 en adelante';
                          }
                          if (text.compareTo(limaTodayText()) > 0) {
                            return 'La fecha no puede estar en el futuro';
                          }
                        }
                        if (field.type == FieldType.number &&
                            text.isNotEmpty &&
                            double.tryParse(text) == null) {
                          return 'Ingresa un número válido';
                        }
                        return field.validator?.call(text);
                      },
                      maxLines:
                          field.keyName.toLowerCase().contains('observ') ||
                                  field.keyName == 'notes' ||
                                  field.keyName == 'description'
                              ? 2
                              : 1,
                    ),
                ],
              ]),
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancelar')),
          FilledButton.icon(
              onPressed: _canSave ? _save : null,
              icon: const Icon(Icons.save_outlined),
              label: const Text('Guardar')),
        ],
      );
}

Future<void> showInfo(BuildContext context, String message) async {
  await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
            content: Text(message),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Entendido'))
            ],
          ));
}

String todayText() {
  final now = DateTime.now();
  return '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
}

double toDouble(dynamic value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? 0;
}

String numberText(dynamic value) {
  final number = toDouble(value);
  return number == number.roundToDouble()
      ? number.toInt().toString()
      : number.toStringAsFixed(1);
}

String preciseHours(Object? value) =>
    toDouble(value).toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');

String formatDateTime(dynamic value) {
  if (value == null) return 'No registrado';
  final date = DateTime.tryParse(value.toString())?.toLocal();
  if (date == null) return value.toString();
  final dateText =
      '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  if (value.toString().contains('T')) {
    return '$dateText ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  }
  return dateText;
}

String durationText(dynamic start, dynamic end) {
  final startDate = DateTime.tryParse(start?.toString() ?? '');
  final endDate = DateTime.tryParse(end?.toString() ?? '');
  if (startDate == null || endDate == null || endDate.isBefore(startDate)) {
    return 'No disponible';
  }
  final duration = endDate.difference(startDate);
  final hours = duration.inHours;
  final minutes = duration.inMinutes.remainder(60);
  return '$hours h $minutes min';
}

int compareRecentDates(Object? first, Object? second) {
  final a = DateTime.tryParse(first?.toString() ?? '');
  final b = DateTime.tryParse(second?.toString() ?? '');
  if (a == null) return b == null ? 0 : 1;
  if (b == null) return -1;
  return b.compareTo(a);
}

String? _catalogLabelError(String value, int minimum,
    {bool requireLetter = false}) {
  final pattern =
      RegExp(r"^[\p{L}\p{N}][\p{L}\p{M}\p{N} .,'’()/+-]*$", unicode: true);
  final letter = RegExp(r'\p{L}', unicode: true);
  return value.length >= minimum &&
          value.length <= 100 &&
          pattern.hasMatch(value) &&
          (!requireLetter || letter.hasMatch(value))
      ? null
      : 'Usa de $minimum a 100 caracteres con letras, números o separadores comunes';
}

String? catalogNameError(String value) =>
    _catalogLabelError(value, 3, requireLetter: true);

String? technicalLabelError(String value) => _catalogLabelError(value, 1);

String? machineCodeError(String value) =>
    RegExp(r'^[A-Za-z0-9][A-Za-z0-9-]{0,11}$').hasMatch(value)
        ? null
        : 'Usa hasta 12 letras, números o guiones';

String? personNameError(String value) =>
    RegExp(r"^\p{L}[\p{L}\p{M} .’'-]*$", unicode: true).hasMatch(value)
        ? null
        : 'Usa letras y separadores de nombre';

String limaTodayText() => DateTime.now()
    .toUtc()
    .subtract(const Duration(hours: 5))
    .toIso8601String()
    .split('T')
    .first;
