import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../platform/family_safety_channel.dart';
import 'privacy_explanation_page.dart';
import 'safe_search_setup_page.dart';
import 'widgets/family_safety_section_tile.dart';

class FamilySafetyPage extends StatefulWidget {
  const FamilySafetyPage({super.key});

  @override
  State<FamilySafetyPage> createState() => _FamilySafetyPageState();
}

class _FamilySafetyPageState extends State<FamilySafetyPage> {
  static const Color _brandGreen = Color(0xFF388E3C);
  static const String _familyDnsHost = 'family-filter-dns.cleanbrowsing.org';

  final FamilySafetyChannel _familySafetyChannel = FamilySafetyChannel();

  bool? _basicProtectionOn;

  @override
  void initState() {
    super.initState();
    _loadStatuses();
  }

  Future<void> _loadStatuses() async {
    final dns = await _familySafetyChannel.getPrivateDnsState();
    if (!mounted) return;
    setState(() {
      _basicProtectionOn =
          dns.isHostnameMode &&
          dns.host?.trim().toLowerCase() == _familyDnsHost;
    });
  }

  Future<void> _openInfoPage(BuildContext context, Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    if (!mounted) return;
    await _loadStatuses();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(strings.familySafetyTitle),
        centerTitle: true,
        backgroundColor: _brandGreen,
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          Text(
            strings.familySafetyIntro,
            style: TextStyle(color: Colors.grey[700], height: 1.35),
          ),
          const SizedBox(height: 14),
          FamilySafetySectionTile(
            icon: Icons.dns_outlined,
            iconColor: const Color(0xFF2E7D32),
            title: strings.basicWebsiteProtectionTitle,
            subtitle: strings.basicWebsiteProtectionSubtitle,
            statusOn: _basicProtectionOn,
            onTap: () =>
                _openInfoPage(context, const BasicWebsiteProtectionPage()),
          ),
          const SizedBox(height: 10),
          FamilySafetySectionTile(
            icon: Icons.travel_explore_outlined,
            iconColor: const Color(0xFF00796B),
            title: strings.safeSearchSetupTitle,
            subtitle: strings.safeSearchSetupSubtitle,
            statusOn: false,
            showStatus: false,
            onTap: () => _openInfoPage(context, const OtherSafetyGuidePage()),
          ),
          const SizedBox(height: 10),
          FamilySafetySectionTile(
            icon: Icons.privacy_tip_outlined,
            iconColor: const Color(0xFF455A64),
            title: strings.privacyExplanationTitle,
            subtitle: strings.privacyExplanationSubtitle,
            statusOn: false,
            showStatus: false,
            onTap: () => _openInfoPage(context, const PrivacyExplanationPage()),
          ),
        ],
      ),
    );
  }
}
