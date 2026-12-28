import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../models/order_alerts.dart';
import '../../models/request_model.dart';
import '../../providers/writer_provider.dart';
import '../../services/firestore_service.dart';
import 'colleges_screen.dart';
import 'writer_applications_screen.dart';

/// Only the orders that need a person. Everything else runs by itself.
class NeedsActionList extends ConsumerStatefulWidget {
  final List<RequestModel> orders;
  final void Function(RequestModel) onOpen;

  const NeedsActionList({super.key, required this.orders, required this.onOpen});

  @override
  ConsumerState<NeedsActionList> createState() => _NeedsActionListState();
}

class _NeedsActionListState extends ConsumerState<NeedsActionList> {
  late final _serviceAlive = ref.read(firestoreServiceProvider).getServiceAliveStream();

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final alerts = alertsFor(widget.orders, now);
    final applications = ref.watch(writerApplicationsProvider).value?.where((a) => a.isPending).length ?? 0;
    final colleges =
        ref.watch(allCollegesProvider).value?.where((c) => !c.isVerified && c.mergedInto == null).length ?? 0;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        StreamBuilder<DateTime?>(
          stream: _serviceAlive,
          builder: (context, snapshot) {
            final aliveAt = snapshot.data;
            final isDown = snapshot.connectionState != ConnectionState.waiting &&
                !snapshot.hasError &&
                (aliveAt == null || now.difference(aliveAt).inMinutes >= 12);
            if (!isDown) return const SizedBox.shrink();
            return Card(
              color: Colors.red[900],
              child: const ListTile(
                leading: Icon(Icons.cloud_off, color: Colors.white),
                title: Text('Notification service is not running', style: TextStyle(color: Colors.white)),
                subtitle: Text('Offers, chat and notifications are waiting. Check its host.',
                    style: TextStyle(color: Colors.white70)),
              ),
            );
          },
        ),
        if (applications > 0)
          _link(Icons.how_to_reg, 'Check writer applications', '$applications waiting', const WriterApplicationsScreen()),
        if (colleges > 0)
          _link(Icons.school, 'Check new colleges', '$colleges added by students', const CollegesScreen()),
        if (alerts.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 120),
            child: Text('No orders need you. All are moving.',
                textAlign: TextAlign.center, style: GoogleFonts.outfit(color: Colors.white70, fontSize: 16)),
          ),
        for (final alert in alerts)
          Card(
            color: const Color(0xFF1E1E1E),
            child: ListTile(
              onTap: () => widget.onOpen(alert.order),
              leading: Icon(
                alert.isUrgent ? Icons.priority_high : Icons.schedule,
                color: alert.isUrgent ? Colors.redAccent : const Color(0xFFFFAF00),
              ),
              title: Text(alert.text, style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
              subtitle: Text(
                'Order #${alert.order.id.substring(0, 8)} · ${alert.order.pageCount} pages',
                style: GoogleFonts.outfit(color: Colors.white70),
              ),
              trailing: const Icon(Icons.chevron_right, color: Colors.white54),
            ),
          ),
      ],
    );
  }

  Widget _link(IconData icon, String title, String subtitle, Widget screen) => Card(
        color: const Color(0xFF1E1E1E),
        child: ListTile(
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => screen)),
          leading: Icon(icon, color: const Color(0xFFFFAF00)),
          title: Text(title, style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
          subtitle: Text(subtitle, style: GoogleFonts.outfit(color: Colors.white70)),
          trailing: const Icon(Icons.chevron_right, color: Colors.white54),
        ),
      );
}
