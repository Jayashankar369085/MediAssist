
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../services/firestore_service.dart';
import 'profile_screen.dart';

const Color _bg = Color(0xFF0B1120);
const Color _surface = Color(0xFF151F32);
const Color _border = Color(0xFF29364B);
const Color _blue = Color(0xFF60A5FA);
const Color _cyan = Color(0xFF22D3EE);
const Color _green = Color(0xFF4ADE80);
const Color _orange = Color(0xFFFBBF24);
const Color _red = Color(0xFFF87171);
const Color _muted = Color(0xFF9CAEC5);

class DoctorDashboardScreen extends StatefulWidget {
  const DoctorDashboardScreen({super.key});

  @override
  State<DoctorDashboardScreen> createState() =>
      _DoctorDashboardScreenState();
}

class _DoctorDashboardScreenState extends State<DoctorDashboardScreen> {
  int _selectedTab = 0;
  final FirestoreService _service = FirestoreService();

  String get _doctorId =>
      FirebaseAuth.instance.currentUser?.uid ?? '';

  String _today() {
    final now = DateTime.now();
    return '${now.day}/${now.month}/${now.year}';
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return 'D';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  Future<void> _updateAppointment({
    required BuildContext context,
    required String id,
    required Map<String, dynamic> data,
    required bool approve,
  }) async {
    final patientId = (data['patientId'] ?? '').toString();
    final doctorName = (data['doctorName'] ?? 'Doctor').toString();

    if (patientId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Patient information is missing.')),
      );
      return;
    }

    try {
      if (approve) {
        await _service.approveAppointment(id, patientId, doctorName);
      } else {
        await _service.rejectAppointment(
          id,
          patientId,
          doctorName,
          'Appointment rejected by doctor.',
        );
      }

      if (!context.mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            approve
                ? 'Appointment approved successfully.'
                : 'Appointment rejected.',
          ),
          backgroundColor: approve ? Colors.green.shade700 : Colors.red.shade700,
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not update appointment: $e'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }
  
Future<void> _completeAppointment({
  required BuildContext context,
  required String id,
  required Map<String, dynamic> data,
}) async {
  final patientId = (data['patientId'] ?? '').toString();
  final doctorName = (data['doctorName'] ?? 'Doctor').toString();

  if (patientId.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Patient information is missing.')),
    );
    return;
  }

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Complete consultation?'),
      content: const Text(
        'This will save the completed status and notify the patient.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Mark Completed'),
        ),
      ],
    ),
  );

  if (confirmed != true || !context.mounted) return;

  try {
    await _service.completeAppointment(id, patientId, doctorName);

    if (!context.mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Consultation marked as completed.'),
        backgroundColor: Colors.green,
      ),
    );
  } catch (e) {
    if (!context.mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Could not complete appointment: $e'),
        backgroundColor: Colors.red,
      ),
    );
  }
}


  
Widget _statCard(
  String title,
  int count,
  IconData icon,
  Color accent,
) {
  return Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: _surface,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: _border),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: _muted,
                  fontSize: 12,
                  height: 1.25,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Icon(icon, color: accent, size: 21),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          '$count',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 27,
            height: 1.0,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    ),
  );
}


  Widget _sectionTitle(String title, String subtitle) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 19,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: const TextStyle(color: _muted, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _emptyState(String title, String subtitle, IconData icon) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 35),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border),
      ),
      child: Column(
        children: [
          Icon(icon, size: 43, color: _muted),
          const SizedBox(height: 12),
          Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: const TextStyle(color: _muted, fontSize: 13),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _appointmentCard(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
    String status,
  ) {
    final data = doc.data();
    final patient = (data['patientName'] ?? 'Patient').toString();
    final reason = (data['reason'] ?? 'Not specified').toString();
    final date = (data['appointmentDate'] ?? 'Date unavailable').toString();
    final time = (data['appointmentTime'] ?? 'Time unavailable').toString();
    final phone = (data['phone'] ?? '').toString();
    final email = (data['email'] ?? '').toString();
    final age = (data['age'] ?? '').toString();
    final gender = (data['gender'] ?? '').toString();

    final isPending = status == 'Pending';
    final isApproved = status == 'Approved';
    final statusColor = isPending
        ? _orange
        : isApproved
            ? _green
            : _muted;

    return Container(
      margin: const EdgeInsets.only(bottom: 13),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 23,
                backgroundColor: const Color(0xFF233B5B),
                child: Text(
                  _initials(patient),
                  style: const TextStyle(
                    color: _blue,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      patient,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      [if (age.isNotEmpty) '$age years', if (gender.isNotEmpty) gender]
                          .join(' • '),
                      style: const TextStyle(color: _muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  status,
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 17),
          _detailRow(Icons.calendar_month_outlined, date),
          const SizedBox(height: 9),
          _detailRow(Icons.access_time, time),
          const SizedBox(height: 9),
          _detailRow(Icons.medical_information_outlined, reason),
          if (phone.isNotEmpty) ...[
            const SizedBox(height: 9),
            _detailRow(Icons.phone_outlined, phone),
          ],
          if (email.isNotEmpty) ...[
            const SizedBox(height: 9),
            _detailRow(Icons.email_outlined, email),
          ],
          
if (isPending || isApproved) ...[
  const SizedBox(height: 17),
  Row(
    children: [
      if (isPending)
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () => _updateAppointment(
              context: context,
              id: doc.id,
              data: data,
              approve: false,
            ),
            icon: const Icon(Icons.close, size: 17),
            label: const Text('Reject'),
            style: OutlinedButton.styleFrom(
              foregroundColor: _red,
              side: const BorderSide(color: _red),
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
          ),
        ),
      if (isPending) const SizedBox(width: 10),
      Expanded(
        child: isPending
            ? ElevatedButton.icon(
                onPressed: () => _updateAppointment(
                  context: context,
                  id: doc.id,
                  data: data,
                  approve: true,
                ),
                icon: const Icon(Icons.check, size: 17),
                label: const Text('Approve'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF167D5A),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              )
            : ElevatedButton.icon(
                onPressed: () => _completeAppointment(
                  context: context,
                  id: doc.id,
                  data: data,
                ),
                icon: const Icon(Icons.check_circle_outline, size: 17),
                label: const Text('Mark Completed'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF167D5A),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
      ),
    ],
  ),
],

        ],
      ),
    );
  }

  Widget _detailRow(IconData icon, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 17, color: _blue),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(color: Color(0xFFD2DCEB), fontSize: 13),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_doctorId.isEmpty) {
      return const Scaffold(
        backgroundColor: _bg,
        body: Center(
          child: Text(
            'Please sign in to continue.',
            style: TextStyle(color: Colors.white),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'Doctor Dashboard',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            tooltip: 'My profile',
            icon: const Icon(Icons.account_circle_outlined),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ProfileScreen()),
              );
            },
          ),
          const SizedBox(width: 5),
        ],
      ),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('users')
            .doc(_doctorId)
            .snapshots(),
        builder: (context, profileSnapshot) {
          final profile = profileSnapshot.data?.data() ?? {};
          final name = (profile['name'] ?? 'Doctor').toString();
          final specialization =
              (profile['specialization'] ?? 'Healthcare professional')
                  .toString();
          final hospital = (profile['hospital'] ?? '').toString();

          return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: FirebaseFirestore.instance
                .collection('appointments')
                .where('doctorId', isEqualTo: _doctorId)
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Unable to load appointments.\n${snapshot.error}',
                      style: const TextStyle(color: _muted),
                      textAlign: TextAlign.center,
                    ),
                  ),
                );
              }

              if (snapshot.connectionState == ConnectionState.waiting &&
                  !snapshot.hasData) {
                return const Center(
                  child: CircularProgressIndicator(color: _cyan),
                );
              }

              final docs = snapshot.data?.docs ?? [];
              final pending = docs
                  .where((d) => d.data()['status'] == 'Pending')
                  .toList();
              final approved = docs
                  .where((d) => d.data()['status'] == 'Approved')
                  .toList();
              final completed = docs
                  .where((d) => d.data()['status'] == 'Completed')
                  .toList();

              final todayDocs = docs.where((d) {
                final data = d.data();
                return data['appointmentDate'] == _today() &&
                    data['status'] != 'Rejected' &&
                    data['status'] != 'Cancelled';
              }).toList();

              final patientIds = docs
                  .map((d) => d.data()['patientId'])
                  .whereType<String>()
                  .where((id) => id.isNotEmpty)
                  .toSet();

              final visibleDocs = _selectedTab == 0
                  ? pending
                  : _selectedTab == 1
                      ? approved
                      : docs
                          .where((d) =>
                              d.data()['status'] == 'Completed' ||
                              d.data()['status'] == 'Rejected' ||
                              d.data()['status'] == 'Cancelled')
                          .toList();

              visibleDocs.sort((a, b) {
                final aDate =
                    '${a.data()['appointmentDate'] ?? ''} ${a.data()['appointmentTime'] ?? ''}';
                final bDate =
                    '${b.data()['appointmentDate'] ?? ''} ${b.data()['appointmentTime'] ?? ''}';
                return aDate.compareTo(bDate);
              });

              return RefreshIndicator(
                color: _cyan,
                onRefresh: () async {
                  await FirebaseFirestore.instance
                      .collection('appointments')
                      .where('doctorId', isEqualTo: _doctorId)
                      .get();
                },
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 30),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF163B62), Color(0xFF123047)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: const Color(0xFF285174)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'WELCOME BACK',
                                  style: TextStyle(
                                    color: Color(0xFF9BCBFA),
                                    fontSize: 10,
                                    letterSpacing: 1.8,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Dr. $name',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 23,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  specialization,
                                  style: const TextStyle(
                                    color: Color(0xFFC6D9EF),
                                    fontSize: 13,
                                  ),
                                ),
                                if (hospital.isNotEmpty) ...[
                                  const SizedBox(height: 5),
                                  Text(
                                    hospital,
                                    style: const TextStyle(
                                      color: Color(0xFFA8BED7),
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 14),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.calendar_today_outlined,
                                      color: _cyan,
                                      size: 14,
                                    ),
                                    const SizedBox(width: 7),
                                    Text(
                                      _today(),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          CircleAvatar(
                            radius: 34,
                            backgroundColor: const Color(0xFF2C527A),
                            child: Text(
                              _initials(name),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 25),
                    _sectionTitle(
                      'Your Overview',
                      'A snapshot of your appointment activity',
                    ),
                    GridView.count(
                      crossAxisCount: 2,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      childAspectRatio: 1.35,
                      children: [
                        _statCard(
                          "Today's appointments",
                          todayDocs.length,
                          Icons.calendar_month,
                          _blue,
                        ),
                        _statCard(
                          'Pending requests',
                          pending.length,
                          Icons.pending_actions,
                          _orange,
                        ),
                        _statCard(
                          'Confirmed',
                          approved.length,
                          Icons.event_available,
                          _green,
                        ),
                        _statCard(
                          'Patients',
                          patientIds.length,
                          Icons.people_alt_outlined,
                          _cyan,
                        ),
                      ],
                    ),
                    const SizedBox(height: 27),
                    _sectionTitle(
                      'Manage Appointments',
                      'Review requests and track your consultations',
                    ),
                    Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: _surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: _border),
                      ),
                      child: Row(
                        children: [
                          _tabButton('Pending', 0, pending.length),
                          _tabButton('Confirmed', 1, approved.length),
                          _tabButton('History', 2, completed.length),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (visibleDocs.isEmpty)
                      _emptyState(
                        _selectedTab == 0
                            ? 'All caught up!'
                            : _selectedTab == 1
                                ? 'No confirmed appointments'
                                : 'No appointment history yet',
                        _selectedTab == 0
                            ? 'New appointment requests will appear here.'
                            : _selectedTab == 1
                                ? 'Approved appointments will appear here.'
                                : 'Completed and closed appointments will appear here.',
                        _selectedTab == 0
                            ? Icons.task_alt
                            : _selectedTab == 1
                                ? Icons.event_available
                                : Icons.history,
                      )
                    else
                      ...visibleDocs.map(
                        (doc) => _appointmentCard(
                          doc,
                          (doc.data()['status'] ?? 'Unknown').toString(),
                        ),
                      ),
                    const SizedBox(height: 15),
                    if (completed.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.all(15),
                        decoration: BoxDecoration(
                          color: _surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: _border),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.check_circle_outline,
                              color: _green,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                '${completed.length} completed consultation(s)',
                                style: const TextStyle(color: Colors.white),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _tabButton(String label, int index, int count) {
    final selected = _selectedTab == index;

    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedTab = index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 3),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFF24466D) : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: selected ? Colors.white : _muted,
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                '$count',
                style: TextStyle(
                  color: selected ? _cyan : _muted,
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
