import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import '../../controllers/profile_controller.dart';
import '../../models/college_model.dart';
import '../../providers/auth_provider.dart';
import '../../services/notification_service.dart';
import '../../themes/form.dart';
import '../../utils/phone.dart';
import '../../widgets/college_picker.dart';
import '../../widgets/run_action.dart';
import '../writer/writer_application_screen.dart';

/// First-time details. SplashScreen shows the home once they are saved.
class ProfileSetupScreen extends ConsumerStatefulWidget {
  const ProfileSetupScreen({super.key});

  @override
  ConsumerState<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends ConsumerState<ProfileSetupScreen> {
  static const _steps = 4;

  final _pages = PageController();
  final _address = TextEditingController();
  final _phone = TextEditingController();
  College? _college;
  int _page = 0;
  bool _isLocating = false;
  bool _isSaving = false;

  @override
  void dispose() {
    _pages.dispose();
    _address.dispose();
    _phone.dispose();
    super.dispose();
  }

  void _goTo(int page) {
    FocusScope.of(context).unfocus();
    _pages.animateToPage(page, duration: const Duration(milliseconds: 300), curve: Curves.easeInOut);
  }

  Future<void> _detectAddress() async {
    setState(() => _isLocating = true);
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
      final position = await Geolocator.getCurrentPosition();
      final place = (await placemarkFromCoordinates(position.latitude, position.longitude)).first;
      _address.text = [place.street, place.subLocality, place.locality, place.postalCode]
          .where((part) => part?.isNotEmpty ?? false)
          .join(', ');
    } catch (e) {
      debugPrint('Finding the address failed: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not find your location. Please type the address.')));
      }
    }
    if (mounted) setState(() => _isLocating = false);
  }

  Future<void> _finish({required bool asWriter}) async {
    final uid = ref.read(authStateProvider).value?.uid;
    final college = _college;
    if (uid == null || college == null) return;
    final navigator = Navigator.of(context); // This screen is gone once the profile is saved.
    setState(() => _isSaving = true);
    final saved = await runAction(
      context,
      () => ref.read(profileControllerProvider).completeSetup(uid,
          college: college, phone: _phone.text, address: _address.text),
    );
    if (saved && asWriter) {
      navigator.push(MaterialPageRoute(builder: (_) => const WriterApplicationScreen()));
    }
    if (mounted) setState(() => _isSaving = false);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _page == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goTo(_page - 1);
      },
      child: Theme(
        data: formTheme,
        child: Scaffold(
          appBar: AppBar(
            title: Text('Set up profile (${_page + 1}/$_steps)'),
            automaticallyImplyLeading: false,
            leading: _page == 0 ? null : BackButton(onPressed: () => _goTo(_page - 1)),
            actions: [
              if (_page == 0)
                TextButton(
                  onPressed: () => ref.read(authControllerProvider.notifier).signOut(),
                  child: const Text('Sign out'),
                ),
            ],
          ),
          body: SafeArea(
            child: Column(
              children: [
                LinearProgressIndicator(value: (_page + 1) / _steps, color: brandColor),
                Expanded(
                  child: PageView(
                    controller: _pages,
                    physics: const NeverScrollableScrollPhysics(),
                    onPageChanged: (page) => setState(() => _page = page),
                    children: [
                      CollegePicker(
                        selected: _college,
                        onPicked: (college) {
                          setState(() => _college = college);
                          _goTo(1);
                        },
                      ),
                      _step(
                        icon: Icons.phone_android,
                        title: 'Your mobile number',
                        text: 'Only our team can see it. We call if there is a problem with an order.',
                        field: TextField(
                          controller: _phone,
                          keyboardType: TextInputType.phone,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(labelText: '10-digit mobile number', prefixText: '+91 '),
                        ),
                        onNext: normalizePhone(_phone.text) == null ? null : () => _goTo(2),
                      ),
                      _step(
                        icon: Icons.location_on_outlined,
                        title: 'Where should we deliver?',
                        text: 'Hostel and room, or your full address. You can add it later.',
                        field: TextField(
                          controller: _address,
                          maxLines: 3,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(labelText: 'Address'),
                        ),
                        extra: TextButton.icon(
                          onPressed: _isLocating ? null : _detectAddress,
                          icon: const Icon(Icons.my_location),
                          label: Text(_isLocating ? 'Finding…' : 'Use my location'),
                        ),
                        nextLabel: _address.text.trim().isEmpty ? 'Add later' : 'Next',
                        onNext: () {
                          _goTo(3);
                          ref.read(notificationServiceProvider).startEarlyPermissionRequest();
                        },
                      ),
                      _step(
                        icon: Icons.check_circle_outline,
                        title: 'You are all set',
                        text: 'What would you like to do first? You can do both with one account.',
                        nextLabel: _isSaving ? 'Saving…' : 'Get my work written',
                        onNext: _isSaving ? null : () => _finish(asWriter: false),
                        extra: OutlinedButton(
                          onPressed: _isSaving ? null : () => _finish(asWriter: true),
                          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                          child: const Text('Earn as a writer'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _step({
    required IconData icon,
    required String title,
    required String text,
    required VoidCallback? onNext,
    Widget? field,
    Widget? extra,
    String nextLabel = 'Next',
  }) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const SizedBox(height: 32),
        Icon(icon, size: 64, color: brandColor),
        const SizedBox(height: 24),
        Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16)),
        const SizedBox(height: 32),
        if (field != null) ...[field, const SizedBox(height: 16)],
        FilledButton(onPressed: onNext, child: Text(nextLabel)),
        const SizedBox(height: 12),
        if (extra != null) extra,
      ],
    );
  }
}
