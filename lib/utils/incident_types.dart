class IncidentTypeOption {
  final String key;
  final String label;

  const IncidentTypeOption(this.key, this.label);
}

const incidentTypeOptions = <IncidentTypeOption>[
  IncidentTypeOption('perdido', 'Perdido'),
  IncidentTypeOption('agresivo', 'Agresivo'),
  IncidentTypeOption('salud', 'Herido o enfermo'),
  IncidentTypeOption('maltrato', 'Posible maltrato'),
  IncidentTypeOption('abandonado', 'Abandono'),
  IncidentTypeOption('camada', 'Cachorros o camada'),
  IncidentTypeOption('otro', 'Otro'),
];

String incidentTypeLabel(String key) {
  for (final option in incidentTypeOptions) {
    if (option.key == key.toLowerCase()) return option.label;
  }
  if (key.isEmpty) return 'Otro';
  return key[0].toUpperCase() + key.substring(1);
}
