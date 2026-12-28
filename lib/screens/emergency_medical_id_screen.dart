
import 'dart:ui' as ui;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

class EmergencyMedicalIdScreen extends StatefulWidget {
  const EmergencyMedicalIdScreen({super.key});

  @override
  State<EmergencyMedicalIdScreen> createState() =>
      _EmergencyMedicalIdScreenState();
}

class _EmergencyMedicalIdScreenState
    extends State<EmergencyMedicalIdScreen> {
  static const _native = MethodChannel('mediassist/native');

  static const Color navy = Color(0xFF0A0F1E);
  static const Color panel = Color(0xFF151D30);
  static const Color cyan = Color(0xFF06B6D4);

  final _db = FirebaseFirestore.instance;
  final GlobalKey _cardKey = GlobalKey();

  final _blood = TextEditingController();
  final _allergies = TextEditingController();
  final _conditions = TextEditingController();
  final _medications = TextEditingController();
  final _contactName = TextEditingController();
  final _contactPhone = TextEditingController();
  final _address = TextEditingController();

  Map<String, dynamic> _profile = {};
  bool _loading = true;
  bool _saving = false;
  bool _editing = false;
  bool _sharingImage = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  bool get _hasMedicalId {
    const keys = [
      'bloodGroup',
      'allergies',
      'medicalConditions',
      'currentMedications',
      'emergencyContactName',
      'emergencyContactPhone',
      'emergencyAddress',
    ];

    return keys.any(
      (key) => (_profile[key] ?? '').toString().trim().isNotEmpty,
    );
  }

  String _value(String key) {
    final value = (_profile[key] ?? '').toString().trim();
    return value.isEmpty ? 'Not provided' : value;
  }

  String get _name {
    final first = (_profile['firstName'] ?? '').toString().trim();
    final last = (_profile['lastName'] ?? '').toString().trim();
    final name = '$first $last'.trim();
    return name.isEmpty ? 'Patient' : name;
  }

  void _populate() {
    _blood.text = (_profile['bloodGroup'] ?? '').toString();
    _allergies.text = (_profile['allergies'] ?? '').toString();
    _conditions.text =
        (_profile['medicalConditions'] ?? '').toString();
    _medications.text =
        (_profile['currentMedications'] ?? '').toString();
    _contactName.text =
        (_profile['emergencyContactName'] ?? '').toString();
    _contactPhone.text =
        (_profile['emergencyContactPhone'] ?? '').toString();
    _address.text = (_profile['emergencyAddress'] ?? '').toString();
  }

  Future<void> _load() async {
    try {
      final user = FirebaseAuth.instance.currentUser;

      if (user == null) {
        _message('Please sign in again.');
        return;
      }

      final doc = await _db.collection('users').doc(user.uid).get();

      if (!mounted) return;

      _profile = doc.data() ?? {};
      _populate();

      setState(() {
        _editing = !_hasMedicalId;
      });
    } catch (e) {
      _message('Unable to load Medical ID: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      _message('Please sign in again.');
      return;
    }

    final phone = _contactPhone.text.trim();
    if (phone.isNotEmpty && phone.replaceAll(RegExp(r'\D'), '').length < 7) {
      _message('Enter a valid emergency contact number.');
      return;
    }

    setState(() => _saving = true);

    final updates = <String, dynamic>{
      'bloodGroup': _blood.text.trim(),
      'allergies': _allergies.text.trim(),
      'medicalConditions': _conditions.text.trim(),
      'currentMedications': _medications.text.trim(),
      'emergencyContactName': _contactName.text.trim(),
      'emergencyContactPhone': phone,
      'emergencyAddress': _address.text.trim(),
      'medicalIdUpdatedAt': FieldValue.serverTimestamp(),
    };

    try {
      await _db.collection('users').doc(user.uid).set(
        updates,
        SetOptions(merge: true),
      );

      if (!mounted) return;

      setState(() {
        _profile = {..._profile, ...updates};
        _editing = false;
      });

      _message('Medical ID saved successfully.');
    } catch (e) {
      _message('Could not save Medical ID. Check your connection.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _openDialer(String number) async {
    try {
      await _native.invokeMethod<void>(
        'openDialer',
        {'number': number},
      );
    } on PlatformException catch (e) {
      _message('Unable to open dialer: ${e.message ?? e.code}');
    } on MissingPluginException {
      _message(
        'Native dialer is not installed in this build. '
        'Restart the app after adding MainActivity code.',
      );
    } catch (e) {
      _message('Unable to open dialer: $e');
    }
  }

  String _shareText() {
    return '''
MEDIASSIST — MEDICAL ID

Name: $_name
Age: ${_value('age')}
Gender: ${_value('gender')}
Phone: ${_value('phone')}
Blood group: ${_value('bloodGroup')}

Allergies: ${_value('allergies')}
Medical conditions: ${_value('medicalConditions')}
Current medications: ${_value('currentMedications')}

Emergency contact: ${_value('emergencyContactName')}
Emergency contact phone: ${_value('emergencyContactPhone')}
Emergency address: ${_value('emergencyAddress')}

Please verify these details before relying on them in an emergency.
'''.trim();
  }

  Future<void> _share() async {
    try {
      await _native.invokeMethod<void>(
        'shareText',
        {
          'title': 'My MediAssist Medical ID',
          'text': _shareText(),
        },
      );
    } on PlatformException catch (e) {
      _message('Unable to open sharing menu: ${e.message ?? e.code}');
    } on MissingPluginException {
      _message(
        'Native sharing is not available in this build. '
        'Restart the app after adding MainActivity code.',
      );
    } catch (e) {
      _message('Unable to share Medical ID: $e');
    }
  }

  Future<Uint8List?> _captureCard() async {
    final boundary =
        _cardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return null;

    final image = await boundary.toImage(pixelRatio: 3.0);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data?.buffer.asUint8List();
  }

  Future<void> _shareAsImage() async {
    if (_sharingImage) return;

    setState(() => _sharingImage = true);

    try {
      final bytes = await _captureCard();

      if (!mounted) return;

      if (bytes == null || bytes.isEmpty) {
        _message('Could not create the ID card image.');
        return;
      }

      final box = context.findRenderObject() as RenderBox?;
      final origin = box == null
          ? null
          : box.localToGlobal(Offset.zero) & box.size;

      await SharePlus.instance.share(
        ShareParams(
          title: 'My MediAssist Medical ID',
          subject: 'My MediAssist Medical ID',
          text: _shareText(),
          files: [
            XFile.fromData(
              bytes,
              mimeType: 'image/png',
              name: 'mediassist_medical_id.png',
            ),
          ],
          sharePositionOrigin: origin,
        ),
      );
    } catch (e) {
      _message('Unable to share ID card image: $e');
    } finally {
      if (mounted) setState(() => _sharingImage = false);
    }
  }

  Widget _field(
    String label,
    TextEditingController controller, {
    String? hint,
    TextInputType keyboard = TextInputType.text,
    int lines = 1,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextField(
        controller: controller,
        keyboardType: keyboard,
        maxLines: lines,
        style: const TextStyle(color: Colors.white),
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          labelStyle: const TextStyle(color: Colors.white70),
          hintStyle: const TextStyle(color: Colors.white38),
          filled: true,
          fillColor: navy,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(13),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(13),
            borderSide: const BorderSide(color: Colors.white12),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(13),
            borderSide: const BorderSide(color: cyan),
          ),
        ),
      ),
    );
  }

  /// One row on the ID card. Keeps the card compact and easy to scan.
  Widget _cardRow(String label, String value, IconData icon,
      {int maxLines = 2}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: cyan, size: 18),
          const SizedBox(width: 10),
          SizedBox(
            width: 112,
            child: Text(
              label,
              style: const TextStyle(
                color: Colors.white60,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              maxLines: maxLines,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                height: 1.25,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The Medical ID drawn like a real ID card. It is a fixed size so the
  /// shared PNG image looks the same on every phone.
  Widget _idCard() {
    return RepaintBoundary(
      key: _cardKey,
      child: Container(
        width: 430,
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF0E1B2E), Color(0xFF0B2935), Color(0xFF123147)],
          ),
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: cyan.withValues(alpha: 0.65), width: 1.4),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: cyan.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.health_and_safety,
                    color: cyan,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'MEDIASSIST',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.6,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'EMERGENCY MEDICAL ID CARD',
                        style: TextStyle(
                          color: cyan,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Text(
                      'BLOOD GROUP',
                      style: TextStyle(
                        color: Colors.white60,
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFDC2626),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        _value('bloodGroup'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Container(
                    width: 62,
                    height: 74,
                    decoration: BoxDecoration(
                      color: navy,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: const Icon(
                      Icons.person,
                      color: cyan,
                      size: 46,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            height: 1.1,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Age: ${_value('age')}  •  ${_value('gender')}',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Phone: ${_value('phone')}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            _cardRow('ALLERGIES', _value('allergies'),
                Icons.warning_amber_rounded),
            _cardRow('CONDITIONS', _value('medicalConditions'),
                Icons.medical_information),
            _cardRow('MEDICATIONS', _value('currentMedications'),
                Icons.medication),
            const Divider(color: Colors.white24, height: 18),
            const Text(
              'EMERGENCY CONTACT',
              style: TextStyle(
                color: cyan,
                fontSize: 10,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 2),
            _cardRow('Name', _value('emergencyContactName'),
                Icons.contact_phone),
            _cardRow('Phone', _value('emergencyContactPhone'),
                Icons.phone_in_talk),
            _cardRow('Address', _value('emergencyAddress'),
                Icons.location_on),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFDC2626).withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: const Color(0xFFDC2626).withValues(alpha: 0.55),
                ),
              ),
              child: const Text(
                'IN AN EMERGENCY, CALL 112 OR THE CONTACT ABOVE',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.9,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _medicalCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: cyan.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.health_and_safety,
                color: cyan,
                size: 30,
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'MEDICAL ID',
                      style: TextStyle(
                        color: cyan,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.4,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Emergency health profile',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Edit Medical ID',
                onPressed: () => setState(() => _editing = true),
                icon: const Icon(Icons.edit, color: cyan),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: _idCard(),
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton.icon(
              onPressed: _sharingImage ? null : _shareAsImage,
              icon: _sharingImage
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.black,
                      ),
                    )
                  : const Icon(Icons.image),
              label: Text(
                _sharingImage ? 'Preparing image...' : 'Share ID Card Image',
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: cyan,
                foregroundColor: Colors.black,
                textStyle: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _share,
              icon: const Icon(Icons.share),
              label: const Text('Share as Text'),
              style: OutlinedButton.styleFrom(
                foregroundColor: cyan,
                padding: const EdgeInsets.all(15),
                side: const BorderSide(color: cyan),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _editForm() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _hasMedicalId ? 'Edit Medical ID' : 'Set Up Medical ID',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 21,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Save your details once. You can edit them whenever needed.',
            style: TextStyle(color: Colors.white60),
          ),
          const SizedBox(height: 20),
          _field('Blood group', _blood, hint: 'e.g. B+, O-, AB+'),
          _field(
            'Known allergies',
            _allergies,
            hint: 'List allergies, or enter None',
            lines: 2,
          ),
          _field(
            'Medical conditions',
            _conditions,
            hint: 'List conditions, or enter None',
            lines: 2,
          ),
          _field(
            'Current medications',
            _medications,
            hint: 'Medicine names and doses, or None',
            lines: 2,
          ),
          _field('Emergency contact name', _contactName),
          _field(
            'Emergency contact phone',
            _contactPhone,
            keyboard: TextInputType.phone,
          ),
          _field('Emergency address', _address, lines: 2),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save),
              label: Text(_saving ? 'Saving...' : 'Save Medical ID'),
              style: ElevatedButton.styleFrom(
                backgroundColor: cyan,
                foregroundColor: Colors.black,
              ),
            ),
          ),
          if (_hasMedicalId)
            TextButton(
              onPressed: () {
                _populate();
                setState(() => _editing = false);
              },
              child: const Text(
                'Cancel',
                style: TextStyle(color: Colors.white70),
              ),
            ),
        ],
      ),
    );
  }

  Widget _sosButton() {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: () => _openDialer('112'),
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFFDC2626),
          foregroundColor: Colors.white,
          elevation: 7,
          padding: const EdgeInsets.symmetric(vertical: 24),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
        ),
        child: const Column(
          children: [
            Icon(Icons.sos, size: 48),
            SizedBox(height: 8),
            Text(
              'EMERGENCY SOS',
              style: TextStyle(
                fontSize: 23,
                fontWeight: FontWeight.w900,
                letterSpacing: 1,
              ),
            ),
            SizedBox(height: 5),
            Text('Open dialer • 112'),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _blood.dispose();
    _allergies.dispose();
    _conditions.dispose();
    _medications.dispose();
    _contactName.dispose();
    _contactPhone.dispose();
    _address.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: navy,
      appBar: AppBar(
        backgroundColor: navy,
        foregroundColor: Colors.white,
        title: const Text('Emergency & Medical ID'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_editing) _editForm() else _medicalCard(),
                  const SizedBox(height: 26),
                  const Text(
                    'Emergency SOS',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 14),
                  _sosButton(),
                  const SizedBox(height: 20),
                  const Text(
                    'SOS opens the phone dialer. You must confirm '
                    'the call yourself. Keep your medical details '
                    'accurate and share them only with trusted people.',
                    style: TextStyle(
                      color: Colors.white54,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
