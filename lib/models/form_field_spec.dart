/// Define los campos que reutilizan los formularios de la aplicación.
enum FieldType { text, number, dropdown }

class FormFieldSpec {
  const FormFieldSpec(this.keyName, this.label,
      {this.type = FieldType.text,
      this.required = false,
      this.options = const {},
      this.readOnly = false,
      this.noFutureDate = false,
      this.maxLength,
      this.validator,
      this.initial});
  final String keyName;
  final String label;
  final FieldType type;
  final bool required;
  final Map<String, String> options;
  final String? initial;
  final bool readOnly;
  final bool noFutureDate;
  final int? maxLength;
  final String? Function(String)? validator;
}
