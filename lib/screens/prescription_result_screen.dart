import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../services/medicine_service.dart';
import 'reminder_screen.dart';

class PrescriptionResultScreen extends StatefulWidget {
  final List<dynamic>? extractedMedicines;
  final List<String>? rawLines;

  const PrescriptionResultScreen({
    super.key,
    this.extractedMedicines,
    this.rawLines,
  });

  @override
  State<PrescriptionResultScreen> createState() =>
      _PrescriptionResultScreenState();
}

class _PrescriptionResultScreenState
    extends State<PrescriptionResultScreen> {
  final MedicineService _medicineService = MedicineService();

  final List<Map<String, TextEditingController>> medicines = [];

  static const List<String> _dosageUnits = [
    'mg',
    'mcg',
    'g',
    'ml',
    'tablet',
    'capsule',
  ];

  static const List<String> _durationUnits = [
    'Days',
    'Weeks',
    'Months',
  ];

  @override
  void initState() {
    super.initState();

    final extracted = widget.extractedMedicines;

    if (extracted != null && extracted.isNotEmpty) {
      for (final medicine in extracted) {
        if (medicine is! Map) continue;

        medicines.add({
          'medicine': TextEditingController(
            text: (medicine['medicineName'] ?? '').toString(),
          ),
          'dosageValue': TextEditingController(
            text: _numberText(medicine['dosage']),
          ),
          'dosageUnit': TextEditingController(
            text: _normalizeDosageUnit(medicine['dosageUnit']),
          ),
          'morningFreq': TextEditingController(
            text: _freqText(medicine['morning']),
          ),
          'afternoonFreq': TextEditingController(
            text: _freqText(medicine['afternoon']),
          ),
          'nightFreq': TextEditingController(
            text: _freqText(medicine['night']),
          ),
          'durationValue': TextEditingController(
            text: _numberText(medicine['duration']),
          ),
          'durationUnit': TextEditingController(
            text: _normalizeDurationUnit(medicine['durationUnit']),
          ),
          'instructions': TextEditingController(
            text: (medicine['instructions'] ?? '').toString(),
          ),
        });
      }
    }

    if (medicines.isEmpty) {
      addMedicine();
    }
  }

  @override
  void dispose() {
    for (final medicine in medicines) {
      for (final controller in medicine.values) {
        controller.dispose();
      }
    }
    super.dispose();
  }

  static String _numberText(dynamic value) {
    if (value == null) return '';
    if (value is num) {
      if (value == 0) return '';
      if (value == value.roundToDouble()) {
        return value.toInt().toString();
      }
      return value.toString();
    }
    final text = value.toString().trim();
    return text == '0' ? '' : text;
  }

  static String _freqText(dynamic value) {
    final parsed = int.tryParse(value?.toString() ?? '') ?? 0;
    if (parsed < 0) return '0';
    if (parsed > 3) return '3';
    return parsed.toString();
  }

  static String _normalizeDosageUnit(dynamic raw) {
    final unit = (raw ?? 'mg').toString().trim().toLowerCase();
    switch (unit) {
      case 'gm':
      case 'g':
        return 'g';
      case 'ug':
      case 'µg':
      case 'mcg':
        return 'mcg';
      case 'ml':
        return 'ml';
      case 'tablet':
      case 'tab':
        return 'tablet';
      case 'capsule':
      case 'cap':
        return 'capsule';
      case 'mg':
        return 'mg';
      default:
        return 'mg';
    }
  }

  static String _normalizeDurationUnit(dynamic raw) {
    final unit = (raw ?? 'Day').toString().trim().toLowerCase();
    if (unit.startsWith('month')) return 'Months';
    if (unit.startsWith('week')) return 'Weeks';
    return 'Days';
  }

  void addMedicine() {
    medicines.add({
      'medicine': TextEditingController(),
      'dosageValue': TextEditingController(),
      'dosageUnit': TextEditingController(text: 'mg'),
      'morningFreq': TextEditingController(text: '0'),
      'afternoonFreq': TextEditingController(text: '0'),
      'nightFreq': TextEditingController(text: '0'),
      'durationValue': TextEditingController(),
      'durationUnit': TextEditingController(text: 'Days'),
      'instructions': TextEditingController(),
    });

    setState(() {});
  }

  void removeMedicine(int index) {
    if (medicines.length <= 1) return;

    medicines[index].forEach((key, controller) {
      controller.dispose();
    });

    medicines.removeAt(index);

    setState(() {});
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> saveMedicines() async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      _showMessage('Please sign in again to save medicines.');
      return;
    }

    final pending = <Map<String, String>>[];

    for (var i = 0; i < medicines.length; i++) {
      final medicineData = medicines[i];

      final medicine = medicineData['medicine']!.text.trim();
      final dosageValue = medicineData['dosageValue']!.text.trim();
      final dosageUnit = medicineData['dosageUnit']!.text.trim();
      final morning = medicineData['morningFreq']!.text.trim();
      final afternoon = medicineData['afternoonFreq']!.text.trim();
      final night = medicineData['nightFreq']!.text.trim();
      final durationValue = medicineData['durationValue']!.text.trim();
      final durationUnit = medicineData['durationUnit']!.text.trim();
      final instructions = medicineData['instructions']!.text.trim();

      if (medicine.isEmpty) {
        _showMessage('Medicine ${i + 1}: enter a medicine name.');
        return;
      }

      final dosageNumber = int.tryParse(dosageValue);
      if (dosageNumber == null || dosageNumber <= 0) {
        _showMessage('Medicine ${i + 1}: enter a valid dosage number.');
        return;
      }

      final durationNumber = int.tryParse(durationValue);
      if (durationNumber == null || durationNumber <= 0) {
        _showMessage('Medicine ${i + 1}: enter a valid duration.');
        return;
      }

      pending.add({
        'medicine': medicine,
        'dosage': '$dosageNumber $dosageUnit',
        'frequency': '$morning-$afternoon-$night',
        'duration': '$durationNumber $durationUnit',
        'instructions': instructions,
      });
    }

    try {
      for (final item in pending) {
        await _medicineService.saveMedicine(
          uid: user.uid,
          medicine: item['medicine']!,
          dosage: item['dosage']!,
          frequency: item['frequency']!,
          duration: item['duration']!,
          instructions: item['instructions']!,
        );
      }

      if (!mounted) return;

      _showMessage('Medicines Saved Successfully');

      await Future.delayed(const Duration(seconds: 1));

      if (!mounted) return;

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => const ReminderScreen(),
        ),
      );
    } catch (error) {
      _showMessage('Could not save medicines: $error');
    }
  }

  Widget _dropdown({
    required String label,
    required TextEditingController controller,
    required List<String> items,
  }) {
    final current = controller.text;
    final value = items.contains(current) ? current : items.first;

    return DropdownButtonFormField<String>(
      key: ValueKey('$label-$value'),
      isExpanded: true,
      initialValue: value,
      decoration: InputDecoration(labelText: label),
      items: items
          .map((e) => DropdownMenuItem(value: e, child: Text(e)))
          .toList(),
      onChanged: (selected) {
        if (selected != null) {
          controller.text = selected;
        }
      },
    );
  }

  Widget buildMedicineCard(
    int index,
    Map<String, TextEditingController> medicineData,
  ) {
    return Card(
      margin: const EdgeInsets.only(bottom: 20),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                Text(
                  "Medicine ${index + 1}",
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                if (medicines.length > 1)
                  IconButton(
                    tooltip: 'Remove medicine',
                    onPressed: () => removeMedicine(index),
                    icon: const Icon(Icons.delete, color: Colors.red),
                  ),
              ],
            ),
            const SizedBox(height: 15),
            TextField(
              controller: medicineData['medicine'],
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: "Medicine Name",
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 15),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: medicineData['dosageValue'],
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: "Dosage",
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _dropdown(
                    label: 'Unit',
                    controller: medicineData['dosageUnit']!,
                    items: _dosageUnits,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 15),
            Row(
              children: [
                Expanded(
                  child: _dropdown(
                    label: 'Morning',
                    controller: medicineData['morningFreq']!,
                    items: const ['0', '1', '2', '3'],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _dropdown(
                    label: 'Afternoon',
                    controller: medicineData['afternoonFreq']!,
                    items: const ['0', '1', '2', '3'],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _dropdown(
                    label: 'Night',
                    controller: medicineData['nightFreq']!,
                    items: const ['0', '1', '2', '3'],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 15),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: medicineData['durationValue'],
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: "Duration",
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _dropdown(
                    label: 'Duration unit',
                    controller: medicineData['durationUnit']!,
                    items: _durationUnits,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 15),
            TextField(
              controller: medicineData['instructions'],
              decoration: const InputDecoration(
                labelText: "Instructions (e.g. after food)",
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _scanNotice() {
    final extracted = widget.extractedMedicines;

    if (extracted != null && extracted.isNotEmpty) {
      return const SizedBox.shrink();
    }

    final lines = widget.rawLines ?? const <String>[];

    return Card(
      color: Colors.orange.withValues(alpha: 0.12),
      child: ExpansionTile(
        leading: const Icon(Icons.info_outline, color: Colors.orange),
        title: const Text('No medicines were detected automatically'),
        subtitle: Text(
          lines.isEmpty
              ? 'The scanner did not read any text. Add medicines manually below.'
              : 'The scanner read ${lines.length} lines but could not match a medicine. '
                  'Check the scanned text and add medicines below.',
        ),
        children: [
          if (lines.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  lines.join('\n'),
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Prescription Review"),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            const SizedBox(height: 10),
            const Text(
              "Review Medicine Details",
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            _scanNotice(),
            const SizedBox(height: 12),
            ...List.generate(
              medicines.length,
              (index) => buildMedicineCard(index, medicines[index]),
            ),
            SizedBox(
              width: double.infinity,
              height: 55,
              child: ElevatedButton.icon(
                onPressed: addMedicine,
                icon: const Icon(Icons.add),
                label: const Text("Add Another Medicine"),
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 55,
              child: ElevatedButton.icon(
                onPressed: saveMedicines,
                icon: const Icon(Icons.save),
                label: const Text("Save All Medicines"),
              ),
            ),
            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }
}
