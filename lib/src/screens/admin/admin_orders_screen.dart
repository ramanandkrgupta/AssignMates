import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter/services.dart';
import '../../services/firestore_service.dart';
import 'assign_writer_screen.dart';
import '../../models/request_model.dart';
import '../../models/user_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/notification_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../models/order_rules.dart';
import '../../controllers/admin_order_controller.dart';
import '../../widgets/price_dialog.dart';
import '../../widgets/refund_status.dart';
import '../../widgets/run_action.dart';
import '../../widgets/writer_search_status.dart';
import 'needs_action_list.dart';
import '../../widgets/order_attachments.dart';
import '../common/order_chat_screen.dart';
import '../../widgets/animated_notification_icon.dart';
import 'admin_previous_orders_screen.dart';
import '../common/notification_screen.dart';

class AdminOrdersScreen extends ConsumerStatefulWidget {
  /// Shows only this order when set.
  final String? orderId;

  const AdminOrdersScreen({super.key, this.orderId});

  @override
  ConsumerState<AdminOrdersScreen> createState() => _AdminOrdersScreenState();
}

class _AdminOrdersScreenState extends ConsumerState<AdminOrdersScreen> {
  late final _orderStream =
      widget.orderId == null ? null : ref.read(firestoreServiceProvider).getRequestStream(widget.orderId!);

  @override
  Widget build(BuildContext context) {
    if (widget.orderId case final orderId?) return _buildOrderPage(orderId);
    final firestoreService = ref.watch(firestoreServiceProvider);

    return DefaultTabController(
      length: 4,
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          title: Text('Manage Orders', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white)),
          backgroundColor: Colors.black,
          elevation: 0,
          centerTitle: false,
          actions: [
            Consumer(
              builder: (context, ref, child) {
                final unreadCount = ref.watch(unreadNotificationsCountProvider).value ?? 0;
                return Padding(
                  padding: const EdgeInsets.only(right: 8.0),
                  child: Center(
                    child: AnimatedNotificationIcon(
                      unreadCount: unreadCount,
                      iconColor: const Color(0xFFFFAF00),
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const NotificationScreen())),
                    ),
                  ),
                );
              },
            ),
            IconButton(
              icon: const Icon(Icons.history, color: Color(0xFFFFAF00)),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const AdminPreviousOrdersScreen())),
              tooltip: 'Order History',
            ),
            IconButton(
              icon: const Icon(Icons.logout, color: Color(0xFFFFAF00)),
              onPressed: () => ref.read(authControllerProvider.notifier).signOut(),
            ),
          ],
          bottom: TabBar(
            // controller: _tabController, // Removed
            indicatorColor: const Color(0xFFFFAF00),
            labelColor: const Color(0xFFFFAF00),
            unselectedLabelColor: Colors.white70,
            labelStyle: GoogleFonts.outfit(fontWeight: FontWeight.bold),
            tabs: const [
              Tab(text: 'To do'),
              Tab(text: 'Unpaid'),
              Tab(text: 'Paid'),
              Tab(text: 'Final'),
            ],
          ),
        ),
        body: StreamBuilder<List<RequestModel>>(
          stream: firestoreService.getAllRequestsStream(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator(color: Color(0xFFFFAF00)));
            }
            if (snapshot.hasError) {
              return Center(child: Text('Error: ${snapshot.error}', style: const TextStyle(color: Colors.white)));
            }
            final requests = snapshot.data ?? [];

            final activeRequests = requests.where((r) => r.status != 'completed' && r.status != 'cancelled').toList();
            activeRequests.sort((a, b) => b.createdAt.compareTo(a.createdAt));

            return TabBarView(
              children: [
                NeedsActionList(orders: requests, onOpen: _openOrder),

                // 1. Unpaid: No payment yet
                _buildOrderList(activeRequests.where((r) => r.paidAmount == 0).toList(), 0),

                // 2. Paid: Paid something, but writer hasn't uploaded proof
                _buildOrderList(activeRequests.where((r) => r.paidAmount > 0 && r.verificationPhotos.isEmpty).toList(), 1),

                // 3. Final: Writer uploaded proof, order in review or delivering
                _buildOrderList(activeRequests.where((r) => r.verificationPhotos.isNotEmpty).toList(), 2),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildOrderList(List<RequestModel> orders, int tabIndex) {
    return Column(
      children: [

        if (orders.isEmpty)
          Expanded(
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.list_alt, size: 64, color: Colors.grey),
                  const SizedBox(height: 16),
                  Text('No orders found.', style: GoogleFonts.outfit(fontSize: 18, color: Colors.grey)),
                ],
              ),
            ),
          )
        else
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: orders.length,
              itemBuilder: (context, index) {
                orders.sort((a, b) => b.createdAt.compareTo(a.createdAt));
                return _buildRequestCard(context, orders[index]);
              },
            ),
          ),
      ],
    );
  }

  Widget _buildRequestCard(BuildContext context, RequestModel request) {
    return FutureBuilder<AppUser?>(
      future: ref.read(firestoreServiceProvider).getUser(request.studentId),
      builder: (context, userSnapshot) {
        final student = userSnapshot.data;

        Color statusColor;
        String statusText = request.status.toUpperCase().replaceAll('_', ' ');

        // Determine active step index
        int currentStep = 0;
        switch (request.status) {
          case 'created': currentStep = 0; break;
          case 'verified': currentStep = 1; break;
          case 'assigned': currentStep = 2; break;
          case 'payment_pending': currentStep = 3; break;
          case 'in_progress': currentStep = 4; break;
          case 'review_pending': currentStep = 5; break;
          case 'payment_remaining_pending': currentStep = 6; break;
          case 'delivering': currentStep = 7; break;
          case 'completed': currentStep = 8; break;
          case 'cancelled': currentStep = -1; break;
          default: currentStep = 0;
        }

        // Status Logic & Colors
        switch (request.status) {
          case 'completed':
            statusColor = Colors.greenAccent;
            statusText = "ORDER COMPLETED";
            break;
          case 'cancelled':
            statusColor = Colors.redAccent;
            break;
          case 'payment_pending':
          case 'payment_remaining_pending':
          case 'review_pending':
            statusColor = const Color(0xFFE440FF);
            break;
          case 'created':
          case 'verified':
            statusColor = const Color(0xFFFFAF00);
            break;
          case 'assigned':
          case 'in_progress':
          case 'delivering':
            statusColor = const Color(0xFF40C4FF);
            break;
          default: statusColor = Colors.grey;
        }

        final deadlineDiff = request.deadline.difference(DateTime.now());
        final deadlineStr = deadlineDiff.isNegative
            ? 'Overdue'
            : '${deadlineDiff.inDays} days remaining';

        return Container(
          margin: const EdgeInsets.only(bottom: 20),
          decoration: BoxDecoration(
            color: const Color(0xFF1E1E1E),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: Colors.white12),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.4),
                blurRadius: 15,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Student Info Header
              Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 25,
                      backgroundColor: const Color(0xFFFFAF00).withValues(alpha: 0.2),
                      backgroundImage: student?.photoURL != null ? NetworkImage(student!.photoURL!) : null,
                      child: student?.photoURL == null ? const Icon(Icons.person, color: Color(0xFFFFAF00)) : null,
                    ),
                    const SizedBox(width: 15),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                            Text(
                              student?.displayName ?? 'Loading Student...',
                              style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white, fontSize: 18),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Order #${request.id.substring(0, 8)}',
                              style: GoogleFonts.outfit(color: Colors.white24, fontSize: 10, letterSpacing: 1),
                            ),
                          ],
                        ),
                      ),
                    ElevatedButton(
                      onPressed: () => _showCancelDialog(request),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red.withValues(alpha: 0.2),
                        foregroundColor: Colors.redAccent,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      child: Text('Cancel', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 10)),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: statusColor.withValues(alpha: 0.5)),
                      ),
                      child: Text(
                        statusText,
                        style: GoogleFonts.outfit(color: statusColor, fontWeight: FontWeight.bold, fontSize: 10),
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(color: Colors.white10),

              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Instructions Section
                    Text('INSTRUCTIONS', style: GoogleFonts.outfit(color: const Color(0xFFFFAF00), fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 1)),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(12),
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        request.instructions,
                        style: GoogleFonts.outfit(color: Colors.white70, fontSize: 14, height: 1.5),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Location & Contact Row
                    _buildInfoTile(Icons.location_on_outlined, student?.city ?? '...', trailing: 'City'),
                    _buildInfoTile(Icons.school_outlined, student?.collegeId ?? '...', trailing: 'College'),
                    _buildInteractiveTile(
                      Icons.map_outlined,
                      student?.location ?? 'No location provided',
                      onCopy: () {
                        Clipboard.setData(ClipboardData(text: student?.location ?? ''));ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Location copied!')));
                      },
                      label: 'Location',
                    ),
                    if (student?.phoneNumber != null)
                      _buildContactTile(
                        student!.phoneNumber!,
                        onCopy: () {
                          Clipboard.setData(ClipboardData(text: student.phoneNumber!));
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Mobile copied!')));
                        },
                        onCall: () async {
                          final uri = Uri.parse('tel:${student.phoneNumber}');
                          if (await canLaunchUrl(uri)) await launchUrl(uri);
                        },
                      ),

                    const SizedBox(height: 15),
                    // Budget & Deadline
                    Row(
                      children: [
                        Expanded(child: _buildStatBox('Budget', request.budget > 0 ? '₹${request.budget.toStringAsFixed(0)}' : 'TBD', const Color(0xFFFFAF00))),
                        const SizedBox(width: 8),
                        Expanded(child: _buildStatBox('Deadline', deadlineStr, Colors.orangeAccent)),
                        const SizedBox(width: 8),
                        Expanded(child: _buildStatBox('Pages', '${request.pageCount}', Colors.blueAccent)),
                      ],
                    ),

                    const SizedBox(height: 15),
                    // Media Preview Section
                    Text('ATTACHED DOCUMENTS', style: GoogleFonts.outfit(color: Colors.white38, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 1)),
                    const SizedBox(height: 10),
                    OrderAttachments(request: request),

                    const SizedBox(height: 15),
                    // Progress
                    Theme(
                      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                      child: ExpansionTile(
                        title: Text(
                          request.canAssignWriter && request.assignedWriterId == null ? 'Assign a writer' : 'Progress and writer',
                          style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 14, color: const Color(0xFFFFAF00)),
                        ),
                        iconColor: const Color(0xFFFFAF00),
                        collapsedIconColor: const Color(0xFFFFAF00),
                        childrenPadding: const EdgeInsets.only(left: 8, bottom: 8),
                        tilePadding: EdgeInsets.zero,
                        children: [
                          _buildVerticalStep(context, 0, 'Order Placed', 'Request created successfully', currentStep),
                          _buildVerticalStep(context, 1, 'Admin Verification', 'Admin verified request', currentStep),
                          _buildVerticalStep(
                            context,
                            2,
                            'Writer Assigned',
                            request.assignedWriterId != null
                                ? 'Assigned to Writer'
                                : 'Writer has been assigned',
                            currentStep,
                            trailing: request.canAssignWriter
                                ? ElevatedButton(
                                    onPressed: () {
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (context) => AssignWriterScreen(request: request),
                                        ),
                                      );
                                    },
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFFFFAF00),
                                      foregroundColor: Colors.black,
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                                      minimumSize: Size.zero,
                                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                    ),
                                    child: Text(request.assignedWriterId == null ? 'ASSIGN' : 'CHANGE',
                                        style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 10)),
                                  )
                                : null,
                          ),
                          _buildVerticalStep(context, 3, 'Payment', 'Half or Full Payment required', currentStep),
                          _buildVerticalStep(context, 4, 'Writer Started', 'Writer is working', currentStep),
                          _buildVerticalStep(context, 5, 'Writer Completed', 'Work ready for verification', currentStep),
                          if (request.isHalfPayment)
                            _buildVerticalStep(context, 6, 'Final Payment', 'Remaining payment pending', currentStep),
                          _buildVerticalStep(context, 7, 'Delivering', 'Delivering to student', currentStep),
                          _buildVerticalStep(context, 8, 'Order Completed', 'Order delivered successfully', currentStep, isLast: true),
                        ],
                      ),
                    ),

                    const SizedBox(height: 15),
                    // Delivery Info for Admin
                    if (request.status == 'review_pending' || request.status == 'payment_remaining_pending' || request.status == 'delivering')
                      _buildDeliveryManagement(context, request),

                    const SizedBox(height: 15),
                    // Verification Action Bar
                    if (request.canVerify) ...[
                      Text('Before you verify, check the files for a name, phone number or address. The writer will see them.',
                          style: GoogleFonts.outfit(color: Colors.white70, fontSize: 12)),
                      const SizedBox(height: 8),
                      _buildVerificationBar(request),
                      const SizedBox(height: 12),
                    ],
                    if (request.isSearchingWriter || request.canFindWriter) ...[
                      WriterSearchStatus(request: request, onFind: () => _findWriter(request)),
                      const SizedBox(height: 12),
                    ],
                    RefundStatus(request: request),
                    if (request.canRecordPayment)
                      SizedBox(
                        width: double.infinity,
                        child: TextButton(
                          onPressed: () => _recordPayment(request),
                          child: const Text('Record a payment made outside the app',
                              style: TextStyle(color: Color(0xFFFFAF00))),
                        ),
                      ),
                    OrderChatButton(request: request, role: 'admin'),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDeliveryManagement(BuildContext context, RequestModel request) {
    final deliveryController = TextEditingController(text: request.estimatedDeliveryTime ?? '');

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.03),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('DELIVERY MANAGEMENT', style: GoogleFonts.outfit(color: const Color(0xFFFFAF00), fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 1)),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: deliveryController,
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                  decoration: InputDecoration(
                    hintText: 'e.g. Today 5 pm',
                    hintStyle: const TextStyle(color: Colors.white24),
                    labelText: 'Est. Delivery Time',
                    labelStyle: const TextStyle(color: Color(0xFFFFAF00), fontSize: 12),
                    isDense: true,
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Colors.white12)),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFFFFAF00))),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              IconButton(
                icon: const Icon(Icons.save, color: Color(0xFFFFAF00)),
                onPressed: () async {
                  await runAction(
                    context,
                    () => ref.read(adminOrderControllerProvider).setDeliveryTime(request, deliveryController.text),
                    success: 'Delivery time updated',
                  );
                },
              ),
            ],
          ),
          if (request.status == 'delivering' && !request.canComplete)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text('₹${request.balanceDue.toStringAsFixed(0)} is still unpaid. Collect it before you complete the order.',
                  style: GoogleFonts.outfit(color: Colors.orangeAccent, fontSize: 13)),
            ),
          if (request.canComplete)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () async {
                    await runAction(
                      context,
                      () => ref.read(adminOrderControllerProvider).complete(request.id),
                      success: 'Order completed',
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  child: const Text('MARK DELIVERY COMPLETED', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildInfoTile(IconData icon, String text, {String? trailing}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 16, color: Colors.white38),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: GoogleFonts.outfit(color: Colors.white70, fontSize: 14))),
          if (trailing != null) Text(trailing, style: GoogleFonts.outfit(color: Colors.white24, fontSize: 10)),
        ],
      ),
    );
  }

  Widget _buildInteractiveTile(IconData icon, String text, {required VoidCallback onCopy, required String label}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 16, color: Colors.white38),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: GoogleFonts.outfit(color: Colors.white70, fontSize: 14),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.copy, size: 14, color: Color(0xFFFFAF00)),
            onPressed: onCopy,
            constraints: const BoxConstraints(),
            padding: const EdgeInsets.symmetric(horizontal: 8),
          ),
        ],
      ),
    );
  }

  Widget _buildContactTile(String phone, {required VoidCallback onCopy, required VoidCallback onCall}) {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.05), borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          const Icon(Icons.phone_outlined, size: 20, color: Color(0xFFFFAF00)),
          const SizedBox(width: 15),
          Expanded(child: Text(phone, style: GoogleFonts.outfit(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold))),
          IconButton(icon: const Icon(Icons.copy, color: Colors.white38, size: 18), onPressed: onCopy),
          IconButton(icon: const Icon(Icons.call, color: Colors.greenAccent, size: 18), onPressed: onCall),
        ],
      ),
    );
  }

  Widget _buildStatBox(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(15), border: Border.all(color: color.withValues(alpha: 0.3))),
      child: Column(
        children: [
          Text(label, style: GoogleFonts.outfit(color: Colors.white38, fontSize: 10)),
          const SizedBox(height: 4),
          Text(value, style: GoogleFonts.outfit(color: color, fontWeight: FontWeight.bold, fontSize: 13)),
        ],
      ),
    );
  }

  Widget _buildVerificationBar(RequestModel request) {
    final pageController = TextEditingController(text: request.pageCount.toString());

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: const Color(0xFFFFAF00).withValues(alpha: 0.05), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFFFAF00).withValues(alpha: 0.2))),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: pageController,
              keyboardType: TextInputType.number,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              decoration: const InputDecoration(
                isDense: true,
                labelText: 'Edit Pages',
                labelStyle: TextStyle(color: Colors.white38, fontSize: 12),
                border: InputBorder.none,
              ),
            ),
          ),
          const SizedBox(width: 15),
          ElevatedButton(
            onPressed: () async {
              final verified = await runAction(
                context,
                () => ref.read(adminOrderControllerProvider).verify(request.id, int.tryParse(pageController.text.trim())),
                success: 'Order verified',
              );
              if (verified && mounted) await _findWriter(request);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFFAF00),
              foregroundColor: Colors.black,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            ),
            child: Text('VERIFY', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _buildVerticalStep(BuildContext context, int index, String title, String subtitle, int currentIndex, {bool isLast = false, Widget? trailing}) {
    bool isCompleted = index < currentIndex;
    bool isActive = index == currentIndex;
    bool isPending = index > currentIndex;

    Color circleColor;
    Color borderColor;
    Widget? icon;

    if (isCompleted) {
      circleColor = Colors.green;
      borderColor = Colors.green;
      icon = const Icon(Icons.check, size: 14, color: Colors.white);
    } else if (isActive) {
      circleColor = Colors.transparent;
      borderColor = const Color(0xFFFFAF00);
      icon = Container(
        width: 10,
        height: 10,
        decoration: const BoxDecoration(color: Color(0xFFFFAF00), shape: BoxShape.circle),
      );
    } else {
      circleColor = Colors.transparent;
      borderColor = Colors.grey[800]!;
      icon = null;
    }

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                   shape: BoxShape.circle,
                   color: circleColor,
                   border: Border.all(color: borderColor, width: 2),
                   boxShadow: isActive ? [
                     BoxShadow(color: const Color(0xFFFFAF00).withValues(alpha: 0.3), blurRadius: 8, spreadRadius: 2)
                   ] : null,
                ),
                alignment: Alignment.center,
                child: icon,
              ),
              if (!isLast)
                Expanded(
                  child: Container(
                    width: 2,
                    color: isCompleted ? Colors.green : Colors.grey[800],
                  ),
                ),
            ],
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 24.0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: GoogleFonts.outfit(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            color: isActive ? Colors.white : (isCompleted ? Colors.white70 : Colors.grey[600]),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          subtitle,
                          style: GoogleFonts.outfit(fontSize: 12, color: Colors.grey[500]),
                        ),
                      ],
                    ),
                  ),
                  if (trailing != null) trailing,
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showCancelDialog(RequestModel req) async {
    String? selectedReason;
    final otherReasonController = TextEditingController();
    bool showOtherInput = false;

    final reasons = [
      'Incorrect instructions provided',
      'Duplicate request',
      'Writer unavailable for this topic',
      'Policy violation',
      'Other',
    ];

    await showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: const Color(0xFF1E1E1E),
              title: Text('Cancel Order', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white)),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ...reasons.map((reason) => RadioListTile<String>(
                      title: Text(reason, style: GoogleFonts.outfit(color: Colors.white, fontSize: 14)),
                      value: reason,
                      groupValue: selectedReason,
                      activeColor: const Color(0xFFFFAF00),
                      onChanged: (val) {
                        setDialogState(() {
                          selectedReason = val;
                          showOtherInput = val == 'Other';
                        });
                      },
                    )),
                    if (showOtherInput)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        child: TextField(
                          controller: otherReasonController,
                          style: const TextStyle(color: Colors.white),
                          decoration: const InputDecoration(
                            hintText: 'Enter reason...',
                            hintStyle: TextStyle(color: Colors.white24),
                            enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: Colors.white24)),
                            focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: Color(0xFFFFAF00))),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text('BACK', style: GoogleFonts.outfit(color: Colors.grey)),
                ),
                ElevatedButton(
                  onPressed: selectedReason == null ? null : () async {
                    String finalReason = selectedReason!;
                    if (selectedReason == 'Other') {
                      finalReason = otherReasonController.text.trim();
                      if (finalReason.isEmpty) finalReason = 'Other';
                    }

                    final cancelled = await runAction(
                      context,
                      () => ref.read(adminOrderControllerProvider).cancel(req.id, finalReason),
                      success: 'Order #${req.id.substring(0, 5)} cancelled',
                    );
                    if (cancelled && context.mounted) Navigator.pop(context);
                  },
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white),
                  child: Text('CONFIRM CANCEL', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _findWriter(RequestModel request) async {
    final controller = ref.read(adminOrderControllerProvider);
    var order = request;
    var price = 0.0;
    final loaded = await runAction(context, () async {
      final db = ref.read(firestoreServiceProvider);
      // The page count may have just been corrected.
      order = await db.getRequest(request.id) ?? request;
      price = await controller.suggestedPrice(order, await db.getUser(order.studentId));
    });
    if (!loaded || !mounted) return;
    final started = await showDialog<bool>(
      context: context,
      builder: (_) => PriceDialog(
        request: order,
        title: 'Offer to the best writers',
        price: price,
        onSave: (price, payout) => controller.findWriter(order.id, price: price, payout: payout),
      ),
    );
    if (started == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Asking the best writers now')));
    }
  }

  void _openOrder(RequestModel order) => Navigator.push(
      context, MaterialPageRoute(builder: (_) => AdminOrdersScreen(orderId: order.id)));

  Widget _buildOrderPage(String orderId) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text('Order #${orderId.length > 8 ? orderId.substring(0, 8) : orderId}',
            style: GoogleFonts.outfit(color: Colors.white)),
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: StreamBuilder<RequestModel?>(
        stream: _orderStream,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator(color: Color(0xFFFFAF00)));
          }
          final order = snapshot.data;
          if (order == null) {
            return const Center(child: Text('Order not found.', style: TextStyle(color: Colors.white)));
          }
          return ListView(padding: const EdgeInsets.all(16), children: [_buildRequestCard(context, order)]);
        },
      ),
    );
  }

  Future<void> _recordPayment(RequestModel request) async {
    final amountController = TextEditingController(text: request.balanceDue.toStringAsFixed(0));
    final referenceController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Record a payment'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Use this only for money received outside the app, such as cash or a payment link.'),
            TextField(
              controller: amountController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Amount', prefixText: '₹ '),
            ),
            TextField(
              controller: referenceController,
              decoration: const InputDecoration(labelText: 'Reference, or "cash"'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Back')),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Record')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await runAction(
      context,
      () => ref.read(adminOrderControllerProvider).recordManualPayment(
            request.id,
            amount: double.tryParse(amountController.text.trim()),
            reference: referenceController.text.trim(),
            adminId: ref.read(authStateProvider).value?.uid ?? '',
          ),
      success: 'Payment recorded',
    );
  }
}
