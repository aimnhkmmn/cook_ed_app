// ignore_for_file: deprecated_member_use

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import '../../providers/app_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/constants/app_constants.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late TextEditingController _urlController;
  final TextEditingController _householdNameController = TextEditingController();
  final TextEditingController _inviteCodeController = TextEditingController();

  bool _isTestingConnection = false;
  String? _testResult;
  bool _testSuccess = false;

  bool _isHouseholdBusy = false;
  String? _householdFeedback;
  bool _householdFeedbackSuccess = false;

  @override
  void initState() {
    super.initState();
    final currentUrl = context.read<AppProvider>().backendUrl;
    _urlController = TextEditingController(text: currentUrl);
  }

  @override
  void dispose() {
    _urlController.dispose();
    _householdNameController.dispose();
    _inviteCodeController.dispose();
    super.dispose();
  }

  Future<void> _testBackend() async {
    final url = _urlController.text.trim();
    if (url.isEmpty) return;

    setState(() {
      _isTestingConnection = true;
      _testResult = null;
    });

    final cleanUrl = url.endsWith('/') ? url.substring(0, url.length - 1) : url;
    try {
      final response = await http
          .get(Uri.parse('$cleanUrl/health'))
          .timeout(const Duration(seconds: 5));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final geminiConfigured = data['gemini_configured'] == true;
        setState(() {
          _isTestingConnection = false;
          _testSuccess = true;
          _testResult =
              'Connected! Status: Healthy\nGemini API: ${geminiConfigured ? "Configured ✓" : "Missing Key ⚠️"}\nWhisper: ${data["whisper_model"] ?? "base"}';
        });
        if (mounted) {
          context.read<AppProvider>().backendUrl = cleanUrl;
        }
      } else {
        setState(() {
          _isTestingConnection = false;
          _testSuccess = false;
          _testResult = 'Server returned HTTP ${response.statusCode}';
        });
      }
    } catch (e) {
      setState(() {
        _isTestingConnection = false;
        _testSuccess = false;
        _testResult =
            'Could not reach server: $e\n(Make sure "python run.py" is running in backend/)';
      });
    }
  }

  Future<void> _createHousehold() async {
    final name = _householdNameController.text.trim();
    if (name.isEmpty) {
      setState(() {
        _householdFeedbackSuccess = false;
        _householdFeedback = 'Enter a name for your household (e.g., "Home Kitchen").';
      });
      return;
    }

    setState(() {
      _isHouseholdBusy = true;
      _householdFeedback = null;
    });

    final error = await context.read<AppProvider>().createHousehold(name);
    if (!mounted) return;
    setState(() {
      _isHouseholdBusy = false;
      if (error == null) {
        _householdFeedbackSuccess = true;
        _householdFeedback = 'Household created! Share the invite code with members.';
        _householdNameController.clear();
      } else {
        _householdFeedbackSuccess = false;
        _householdFeedback = error;
      }
    });
  }

  Future<void> _joinHousehold() async {
    final code = _inviteCodeController.text.trim().toUpperCase();
    if (code.length < 4) {
      setState(() {
        _householdFeedbackSuccess = false;
        _householdFeedback = 'Enter a valid 6-character invite code.';
      });
      return;
    }

    setState(() {
      _isHouseholdBusy = true;
      _householdFeedback = null;
    });

    final error = await context.read<AppProvider>().joinHousehold(code);
    if (!mounted) return;
    setState(() {
      _isHouseholdBusy = false;
      if (error == null) {
        _householdFeedbackSuccess = true;
        _householdFeedback = 'Joined household! Shared pantry items are now synced.';
        _inviteCodeController.clear();
      } else {
        _householdFeedbackSuccess = false;
        _householdFeedback = error;
      }
    });
  }

  Future<void> _leaveHousehold() async {
    setState(() {
      _isHouseholdBusy = true;
      _householdFeedback = null;
    });
    final error = await context.read<AppProvider>().leaveHousehold();
    if (!mounted) return;
    setState(() {
      _isHouseholdBusy = false;
      if (error == null) {
        _householdFeedbackSuccess = true;
        _householdFeedback = 'Left household. Viewing your personal pantry again.';
      } else {
        _householdFeedbackSuccess = false;
        _householdFeedback = error;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final mutedColor =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.65);

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.tune_rounded, color: AppTheme.primaryGreen),
            SizedBox(width: 8),
            Text('Settings & Account'),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          // Account & Profile Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.account_circle_rounded, color: AppTheme.primaryGreen),
                      SizedBox(width: 10),
                      Text(
                        'Account & Profile',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 22,
                        backgroundColor:
                            AppTheme.primaryGreen.withValues(alpha: 0.15),
                        child: Text(
                          (provider.currentUserName ?? 'C').substring(0, 1).toUpperCase(),
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 18,
                            color: AppTheme.primaryGreen,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              provider.currentUserName ?? 'Cook-Ed Chef',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            if (provider.currentUserEmail != null)
                              Text(
                                provider.currentUserEmail!,
                                style: TextStyle(fontSize: 13, color: mutedColor),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: provider.isLiveSupabase
                              ? AppTheme.cardamom
                              : AppTheme.accentAmber,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        provider.isLiveSupabase
                            ? 'Connected to Live Supabase'
                            : 'Offline Local Mode',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: provider.isLiveSupabase
                              ? AppTheme.cardamom
                              : AppTheme.accentAmber,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.chili,
                        side: const BorderSide(color: AppTheme.chili),
                      ),
                      onPressed: () async {
                        await provider.signOutFromSupabase();
                      },
                      icon: const Icon(Icons.logout_rounded),
                      label: const Text('Sign Out'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Household Sharing Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.groups_rounded, color: AppTheme.accentOrange),
                      SizedBox(width: 10),
                      Text(
                        'Household Pantry Sharing',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Share a single virtual pantry with family or housemates so everyone sees real-time stock.',
                    style: TextStyle(fontSize: 13, color: mutedColor, height: 1.4),
                  ),
                  const SizedBox(height: 16),
                  if (provider.currentHousehold != null) ...[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppTheme.cardamom.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppTheme.cardamom.withValues(alpha: 0.5),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            provider.currentHousehold!.name,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              const Text(
                                'Invite Code: ',
                                style: TextStyle(fontSize: 13),
                              ),
                              SelectableText(
                                provider.currentHousehold!.inviteCode,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 1.5,
                                  color: AppTheme.primaryGreen,
                                ),
                              ),
                              const Spacer(),
                              IconButton(
                                icon: const Icon(Icons.copy_rounded, size: 18),
                                tooltip: 'Copy invite code',
                                onPressed: () {
                                  Clipboard.setData(
                                    ClipboardData(
                                      text: provider.currentHousehold!.inviteCode,
                                    ),
                                  );
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Invite code copied!'),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                          if (provider.householdMembers.isNotEmpty) ...[
                            const Divider(height: 18),
                            Text(
                              'Members (${provider.householdMembers.length})',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: mutedColor,
                              ),
                            ),
                            const SizedBox(height: 6),
                            ...provider.householdMembers.map(
                              (m) => Padding(
                                padding: const EdgeInsets.symmetric(vertical: 2),
                                child: Row(
                                  children: [
                                    const Icon(Icons.person_outline, size: 16),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        m.fullName ?? m.email ?? m.userId,
                                        style: const TextStyle(fontSize: 13),
                                      ),
                                    ),
                                    Text(
                                      m.role,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: mutedColor,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _isHouseholdBusy ? null : _leaveHousehold,
                      icon: const Icon(Icons.exit_to_app_rounded),
                      label: const Text('Leave Household'),
                    ),
                  ] else ...[
                    TextField(
                      controller: _householdNameController,
                      decoration: const InputDecoration(
                        labelText: 'New Household Name',
                        hintText: 'e.g., Apartment 4B Kitchen',
                        prefixIcon: Icon(Icons.home_outlined),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _isHouseholdBusy ? null : _createHousehold,
                        icon: const Icon(Icons.add_home_outlined),
                        label: const Text('Create Household'),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _inviteCodeController,
                      textCapitalization: TextCapitalization.characters,
                      decoration: const InputDecoration(
                        labelText: 'Or Join with Invite Code',
                        hintText: 'e.g., AB12CD',
                        prefixIcon: Icon(Icons.vpn_key_outlined),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _isHouseholdBusy ? null : _joinHousehold,
                        icon: const Icon(Icons.group_add_outlined),
                        label: const Text('Join Household'),
                      ),
                    ),
                  ],
                  if (_householdFeedback != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: (_householdFeedbackSuccess
                                ? AppTheme.cardamom
                                : AppTheme.chili)
                            .withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: _householdFeedbackSuccess
                              ? AppTheme.cardamom
                              : AppTheme.chili,
                        ),
                      ),
                      child: Text(
                        _householdFeedback!,
                        style: TextStyle(
                          fontSize: 12,
                          color: _householdFeedbackSuccess
                              ? AppTheme.cardamom
                              : AppTheme.chili,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Backend Configuration Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.dns_rounded, color: AppTheme.primaryGreen),
                      SizedBox(width: 10),
                      Text(
                        'FastAPI AI Backend',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Handles Whisper speech transcription, Gemini multimodal OCR & NLP, and portion calculations.',
                    style: TextStyle(fontSize: 13, color: mutedColor, height: 1.4),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _urlController,
                    decoration: const InputDecoration(
                      labelText: 'Backend Base URL',
                      hintText: 'http://10.0.2.2:8000',
                      prefixIcon: Icon(Icons.link_rounded),
                    ),
                    onSubmitted: (val) {
                      provider.backendUrl = val.trim();
                    },
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Quick Presets:',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ActionChip(
                        label: const Text('10.0.2.2:8000 (Android)'),
                        onPressed: () {
                          _urlController.text = 'http://10.0.2.2:8000';
                          provider.backendUrl = 'http://10.0.2.2:8000';
                        },
                      ),
                      ActionChip(
                        label: const Text('127.0.0.1:8000 (Web/Local)'),
                        onPressed: () {
                          _urlController.text = 'http://127.0.0.1:8000';
                          provider.backendUrl = 'http://127.0.0.1:8000';
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: _isTestingConnection ? null : _testBackend,
                    icon: _isTestingConnection
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.network_check_rounded),
                    label: Text(
                      _isTestingConnection
                          ? 'Pinging Server...'
                          : 'Test Connection & Save',
                    ),
                  ),
                  if (_testResult != null) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: (_testSuccess ? AppTheme.cardamom : AppTheme.chili)
                            .withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: _testSuccess ? AppTheme.cardamom : AppTheme.chili,
                          width: 1,
                        ),
                      ),
                      child: Text(
                        _testResult!,
                        style: TextStyle(
                          fontSize: 12,
                          color: _testSuccess ? AppTheme.cardamom : AppTheme.chili,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // About Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.info_outline_rounded, color: AppTheme.accentOrange),
                      SizedBox(width: 10),
                      Text(
                        'About Cook-Ed',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    AppConstants.appTagline,
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Built for CAT301. Transforms viral cooking videos (TikTok, Instagram Reels, YouTube Shorts) into actionable recipes with intelligent portion scaling and zero-waste pantry stock checking.',
                    style: TextStyle(fontSize: 12, color: mutedColor, height: 1.4),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
