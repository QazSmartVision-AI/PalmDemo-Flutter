import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qsvpalm/qsvpalm.dart';

import 'enrolled_screen.dart';
import 'gallery_screens.dart';
import 'home_card.dart';
import 'live_enroll_screen.dart';
import 'live_identify_screen.dart';
import 'quickstart_screen.dart';
import 'services.dart';
import 'ui.dart';

/// Home: Enroll, Identify, the list of enrolled palms, the quickstart and the license status.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  PalmException? _licenseError;
  bool _licenseChecked = false;
  int _enrolled = 0;
  String _appId = '';

  @override
  void initState() {
    super.initState();
    _refresh();
    QsvPalm.applicationId().then((id) => setState(() => _appId = id));
  }

  /// Loads the SDK (which activates the license) and counts the enrolled people.
  Future<void> _refresh() async {
    try {
      await Services.sdk();
      _licenseError = null;
    } on PalmException catch (error) {
      _licenseError = error;
    }
    final store = await Services.store();
    if (!mounted) return;
    setState(() {
      _licenseChecked = true;
      _enrolled = store.size;
    });
  }

  Future<void> _open(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    _refresh();
  }

  Future<void> _chooseSource({required bool identify}) async {
    final live = await showDialog<bool>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(identify ? 'Identify palm' : 'Enroll palm'),
        children: [
          SimpleDialogOption(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Live camera')),
          SimpleDialogOption(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Choose from gallery')),
        ],
      ),
    );
    if (live == null || !mounted) return;
    if (live) return _open(identify ? const LiveIdentifyScreen() : const LiveEnrollScreen());
    final file = await ImagePicker().pickImage(source: ImageSource.gallery, requestFullMetadata: false);
    if (file == null || !mounted) return;
    await _open(identify ? IdentifyScreen(path: file.path) : EnrollScreen(path: file.path));
  }

  void _showLicenseDetails() {
    final error = _licenseError;
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Palm SDK license'),
        content: Text(error == null
            ? 'Status: Activated\nThis app: $_appId'
            : 'Status: Not activated (${error.code})\n${error.message}\nThis app: $_appId'),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK'))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final tall = MediaQuery.sizeOf(context).height >= 720;
    final active = _licenseChecked && _licenseError == null;
    final licenseColor = !_licenseChecked
        ? Theme.of(context).colorScheme.onSurfaceVariant
        : active
            ? AppColors.live
            : AppColors.spoof;
    return Scaffold(
      body: ListView(padding: EdgeInsets.zero, children: [
        Container(
          padding: EdgeInsets.fromLTRB(24, top + (tall ? 14 : 12), 24, tall ? 18 : 16),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [AppColors.brandPrimary, AppColors.brandBright],
            ),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Row(children: [
              BrandLogo(size: 40),
              SizedBox(width: 12),
              Text('QazSmartVision.AI',
                  style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
            ]),
            const SizedBox(height: 12),
            Text('Palm Demo',
                style: TextStyle(color: Colors.white, fontSize: tall ? 36 : 28, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text('On-device palm recognition',
                style: TextStyle(color: AppColors.brandAccent, fontSize: tall ? 16 : 14, height: 1.4)),
          ]),
        ),
        Padding(
          padding: EdgeInsets.all(tall ? 20 : 16),
          child: Column(children: [
            HomeCard(
              icon: Icons.person_add_alt_1_outlined,
              title: 'Enroll palm',
              subtitle: 'From a photo or the camera',
              onTap: () => _chooseSource(identify: false),
            ),
            HomeCard(
              icon: Icons.front_hand_outlined,
              title: 'Identify palm',
              subtitle: 'Live camera or a photo',
              onTap: () => _chooseSource(identify: true),
            ),
            HomeCard(
              icon: Icons.groups_outlined,
              title: 'Enrolled palms',
              subtitle: people(_enrolled),
              onTap: () => _open(const EnrolledScreen()),
            ),
            HomeCard(
              icon: Icons.menu_book_outlined,
              title: 'Quickstart',
              subtitle: 'Add the SDK, read a first result',
              onTap: () => _open(const QuickstartScreen()),
            ),
            HomeCard(
              icon: active ? Icons.verified_user_outlined : Icons.error_outline,
              iconColor: licenseColor,
              title: 'License',
              subtitle: !_licenseChecked
                  ? 'Checking…'
                  : active
                      ? 'Activated'
                      : 'Not activated · ${_licenseError!.message}',
              subtitleColor: licenseColor,
              onTap: _licenseChecked ? _showLicenseDetails : null,
            ),
          ]),
        ),
      ]),
    );
  }
}
