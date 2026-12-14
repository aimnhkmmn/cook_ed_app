// ignore_for_file: deprecated_member_use

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../providers/app_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../models/recipe.dart';
import 'recipe_review_screen.dart';

class VideoIngestScreen extends StatefulWidget {
  const VideoIngestScreen({super.key});

  @override
  State<VideoIngestScreen> createState() => _VideoIngestScreenState();
}

class _VideoIngestScreenState extends State<VideoIngestScreen> {
  final _urlController = TextEditingController();

  /// Shown under the buttons when the last attempt failed.
  String? _error;

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  Future<void> _handleIngest() async {
    final url = _urlController.text.trim();
    if (url.isEmpty) {
      setState(() => _error = 'Paste a TikTok, Instagram Reel or YouTube Shorts link first.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _error = null);
    final provider = context.read<AppProvider>();
    final recipe = await provider.ingestVideoUrl(url);
    _showResult(provider, recipe);
  }

  Future<void> _handleUpload() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.video,
      withData: kIsWeb, // web has no file path; mobile/desktop stream from disk
    );
    if (picked == null || picked.files.isEmpty || !mounted) return;
    final file = picked.files.single;

    setState(() => _error = null);
    final provider = context.read<AppProvider>();
    final recipe = await provider.ingestVideoFile(
      path: kIsWeb ? null : file.path,
      bytes: kIsWeb ? file.bytes : null,
      filename: file.name,
    );
    _showResult(provider, recipe);
  }

  void _showResult(AppProvider provider, Recipe? recipe) {
    if (!mounted) return;
    if (recipe == null) {
      setState(() => _error = provider.errorMessage ?? 'Could not read this video.');
      return;
    }
    // Nothing is saved yet: the user reviews and corrects the recipe first.
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => RecipeReviewScreen(draft: recipe)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.video_library_rounded, color: AppTheme.accentOrange),
            SizedBox(width: 8),
            Text('Video Recipe Ingestion'),
          ],
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Intro Card
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    AppTheme.primaryDarkGreen.withValues(alpha: 0.4),
                    AppTheme.primaryGreen.withValues(alpha: 0.1),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppTheme.primaryGreen.withValues(alpha: 0.3)),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.auto_awesome, color: AppTheme.accentAmber, size: 24),
                      SizedBox(width: 8),
                      Text(
                        'AI Video to Structured Recipe',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Paste a short-form video link or upload a video. Cook-Ed listens to the audio, reads the caption, and builds the ingredient list and steps. You review and correct it before it is saved.',
                    style: TextStyle(fontSize: 13, height: 1.4, color: Colors.white70),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // URL Input Field
            TextField(
              controller: _urlController,
              decoration: InputDecoration(
                labelText: 'Paste Video URL',
                hintText: 'https://tiktok.com/@... or Shorts, Reels',
                prefixIcon: const Icon(Icons.link_rounded),
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.content_paste_rounded),
                      tooltip: 'Paste from clipboard',
                      onPressed: () async {
                        final data = await Clipboard.getData('text/plain');
                        if (data?.text != null) {
                          _urlController.text = data!.text!;
                        }
                      },
                    ),
                    if (_urlController.text.isNotEmpty)
                      IconButton(
                        icon: const Icon(Icons.clear_rounded),
                        onPressed: () => setState(() => _urlController.clear()),
                      ),
                  ],
                ),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),

            // Ingest Button or Pipeline Progress Tracker
            if (provider.isIngesting)
              _buildPipelineProgress(provider)
            else ...[
              ElevatedButton.icon(
                onPressed: _handleIngest,
                icon: const Icon(Icons.auto_fix_high_rounded),
                label: const Text('Extract & Structure Recipe'),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _handleUpload,
                icon: const Icon(Icons.upload_file_rounded),
                label: const Text('Upload a video instead'),
              ),
            ],

            if (_error != null && !provider.isIngesting) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.red.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.red.withValues(alpha: 0.5)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.error_outline, color: Colors.redAccent, size: 20),
                    const SizedBox(width: 10),
                    Expanded(child: Text(_error!, style: const TextStyle(fontSize: 13, height: 1.4))),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 24),
            Text(
              'Tip: public videos work best. Private or login-only videos cannot be read from a link, '
              'but you can download them and use "Upload a video instead".',
              style: TextStyle(fontSize: 12, color: Colors.grey[500], height: 1.4),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPipelineProgress(AppProvider provider) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Theme.of(context).cardTheme.color,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.primaryGreen.withValues(alpha: 0.5)),
      ),
      child: Column(
        children: [
          LinearProgressIndicator(
            value: provider.ingestProgress,
            backgroundColor: Colors.grey[800],
            color: AppTheme.primaryGreen,
            minHeight: 8,
            borderRadius: BorderRadius.circular(4),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: AppTheme.primaryGreen,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  provider.ingestStatusText,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
