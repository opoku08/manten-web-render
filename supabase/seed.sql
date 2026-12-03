-- Máquinas de demostración disponibles para «Asignar existente».
INSERT INTO manten.machines(code, name, type, brand, model, status)
VALUES
  ('MA-901', 'Desbrozadora de reserva', 'Desbrozadora', 'STIHL', 'FS 120', 'Operativa'),
  ('MA-902', 'Cortasetos de reserva', 'Cortasetos', 'Husqvarna', '525HE4', 'Operativa'),
  ('MA-903', 'Sopladora de reserva', 'Sopladora', 'STIHL', 'BR 450', 'Operativa')
ON CONFLICT (code) DO NOTHING;
