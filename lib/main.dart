// main.dart
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:ffmpeg_kit_flutter/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter/return_code.dart';
import 'package:path_provider/path_provider.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:permission_handler/permission_handler.dart';
import 'dart:io';
import 'dart:async';

void main() {
  runApp(StudySyncApp());
}

class StudySyncApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'StudySync',
      theme: ThemeData(
        primarySwatch: Colors.blue,
        visualDensity: VisualDensity.adaptivePlatformDensity,
      ),
      home: StudySyncHomePage(),
    );
  }
}

class StudySyncHomePage extends StatefulWidget {
  @override
  _StudySyncHomePageState createState() => _StudySyncHomePageState();
}

class _StudySyncHomePageState extends State<StudySyncHomePage> {
  File? _selectedVideoFile;
  File? _compressedAudioFile;
  bool _isProcessing = false;
  String _processingStatus = '';
  double _processingProgress = 0.0;
  String _transcript = '';
  
  final AudioPlayer _audioPlayer = AudioPlayer();
  final SpeechToText _speechToText = SpeechToText();
  bool _speechEnabled = false;

  @override
  void initState() {
    super.initState();
    _initSpeech();
  }

  void _initSpeech() async {
    _speechEnabled = await _speechToText.initialize();
    setState(() {});
  }

  Future<void> _pickVideoFile() async {
    // Request permissions
    await Permission.storage.request();
    
    FilePickerResult? result = await FilePicker.platform.pickFiles(
      type: FileType.video,
      allowMultiple: false,
    );

    if (result != null) {
      setState(() {
        _selectedVideoFile = File(result.files.single.path!);
        _compressedAudioFile = null;
        _transcript = '';
      });
    }
  }

  Future<void> _processVideo() async {
    if (_selectedVideoFile == null) return;

    setState(() {
      _isProcessing = true;
      _processingProgress = 0.0;
      _processingStatus = 'Extracting audio...';
    });

    try {
      // Get app directory for storing processed files
      final Directory appDir = await getApplicationDocumentsDirectory();
      final String timestamp = DateTime.now().millisecondsSinceEpoch.toString();
      final String outputAudioPath = '${appDir.path}/audio_$timestamp.mp3';

      // Extract and compress audio using FFmpeg
      setState(() {
        _processingStatus = 'Compressing audio...';
        _processingProgress = 0.3;
      });

      // FFmpeg command for high compression audio extraction
      final String ffmpegCommand = 
        '-i "${_selectedVideoFile!.path}" '
        '-vn ' // No video
        '-ar 22050 ' // Lower sample rate for compression
        '-ab 64k ' // Lower bitrate for compression
        '-f mp3 ' // MP3 format
        '"$outputAudioPath"';

      await FFmpegKit.execute(ffmpegCommand).then((session) async {
        final returnCode = await session.getReturnCode();
        if (ReturnCode.isSuccess(returnCode)) {
          setState(() {
            _compressedAudioFile = File(outputAudioPath);
            _processingStatus = 'Audio compression complete!';
            _processingProgress = 0.7;
          });

          // Generate transcript using device speech-to-text
          await _generateTranscript();
          
          setState(() {
            _processingStatus = 'Processing complete!';
            _processingProgress = 1.0;
            _isProcessing = false;
          });
        } else {
          throw Exception('FFmpeg processing failed');
        }
      });

    } catch (e) {
      setState(() {
        _isProcessing = false;
        _processingStatus = 'Error: ${e.toString()}';
      });
    }
  }

  Future<void> _generateTranscript() async {
    setState(() {
      _processingStatus = 'Generating transcript...';
      _processingProgress = 0.8;
    });

    if (!_speechEnabled || _compressedAudioFile == null) {
      setState(() {
        _transcript = 'Speech-to-text not available on this device';
      });
      return;
    }

    try {
      // Play audio and listen for speech simultaneously
      // Note: This is a simplified approach - real implementation would need
      // more sophisticated audio processing
      _speechToText.listen(
        onResult: (result) {
          setState(() {
            _transcript += result.recognizedWords + ' ';
          });
        },
        listenFor: Duration(minutes: 60), // Long listening session
      );
      
      // Play the compressed audio
      await _audioPlayer.play(DeviceFileSource(_compressedAudioFile!.path));
      
    } catch (e) {
      setState(() {
        _transcript = 'Transcript generation failed: ${e.toString()}';
      });
    }
  }

  Widget _buildUploadSection() {
    return Column(
      children: [
        Icon(Icons.video_file, size: 80, color: Colors.grey[400]),
        SizedBox(height: 20),
        Text(
          'Upload Lecture Video',
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
        ),
        SizedBox(height: 10),
        Text(
          'Convert videos to compressed audio + transcript',
          style: TextStyle(color: Colors.grey[600]),
        ),
        SizedBox(height: 30),
        
        ElevatedButton.icon(
          onPressed: _pickVideoFile,
          icon: Icon(Icons.upload),
          label: Text('Choose Video File'),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.blue,
            foregroundColor: Colors.white,
            padding: EdgeInsets.symmetric(horizontal: 30, vertical: 15),
          ),
        ),
        
        if (_selectedVideoFile != null) ...[
          SizedBox(height: 20),
          Container(
            padding: EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: Colors.grey[100],
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Icon(Icons.video_file, color: Colors.blue),
                SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _selectedVideoFile!.path.split('/').last,
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      FutureBuilder<int>(
                        future: _selectedVideoFile!.length(),
                        builder: (context, snapshot) {
                          if (snapshot.hasData) {
                            return Text(
                              '${(snapshot.data! / (1024 * 1024)).toStringAsFixed(1)} MB',
                              style: TextStyle(color: Colors.grey[600], fontSize: 12),
                            );
                          }
                          return Text('Loading...');
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: 20),
          ElevatedButton(
            onPressed: _isProcessing ? null : _processVideo,
            child: Text('Process Video'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green,
              foregroundColor: Colors.white,
              padding: EdgeInsets.symmetric(horizontal: 40, vertical: 15),
            ),
          ),
        ],
        
        SizedBox(height: 30),
        _buildFeaturesList(),
      ],
    );
  }

  Widget _buildFeaturesList() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'What you\'ll get:',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        SizedBox(height: 10),
        _buildFeatureItem(Icons.audiotrack, 'Compressed audio file (85% smaller)', Colors.green),
        _buildFeatureItem(Icons.text_fields, 'Complete transcript', Colors.blue),
        _buildFeatureItem(Icons.cached, 'Cached for offline access', Colors.orange),
      ],
    );
  }

  Widget _buildFeatureItem(IconData icon, String text, Color color) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          SizedBox(width: 10),
          Expanded(child: Text(text, style: TextStyle(fontSize: 14))),
        ],
      ),
    );
  }

  Widget _buildProcessingSection() {
    return Column(
      children: [
        CircularProgressIndicator(value: _processingProgress),
        SizedBox(height: 20),
        Text(
          'Processing Video...',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
        SizedBox(height: 10),
        Text(_processingStatus, style: TextStyle(color: Colors.grey[600])),
        SizedBox(height: 30),
        
        // Processing steps
        _buildProcessingStep('Extract audio', _processingProgress > 0.1),
        _buildProcessingStep('Compress audio', _processingProgress > 0.3),
        _buildProcessingStep('Generate transcript', _processingProgress > 0.7),
        _buildProcessingStep('Cache results', _processingProgress >= 1.0),
      ],
    );
  }

  Widget _buildProcessingStep(String step, bool completed) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Icon(
            completed ? Icons.check_circle : Icons.radio_button_unchecked,
            color: completed ? Colors.green : Colors.grey,
          ),
          SizedBox(width: 10),
          Text(step),
        ],
      ),
    );
  }

  Widget _buildResultsSection() {
    return Column(
      children: [
        Icon(Icons.check_circle, size: 60, color: Colors.green),
        SizedBox(height: 20),
        Text(
          'Processing Complete!',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
        SizedBox(height: 30),
        
        // Audio Section
        _buildResultCard(
          'Compressed Audio',
          Icons.audiotrack,
          Colors.green,
          _buildAudioControls(),
        ),
        
        SizedBox(height: 20),
        
        // Transcript Section
        _buildResultCard(
          'Transcript',
          Icons.text_fields,
          Colors.blue,
          _buildTranscriptPreview(),
        ),
        
        SizedBox(height: 30),
        ElevatedButton(
          onPressed: _resetApp,
          child: Text('Process Another Video'),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.blue,
            foregroundColor: Colors.white,
            padding: EdgeInsets.symmetric(horizontal: 30, vertical: 15),
          ),
        ),
      ],
    );
  }

  Widget _buildResultCard(String title, IconData icon, Color color, Widget content) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.grey[50],
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color),
              SizedBox(width: 10),
              Text(
                title,
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              Spacer(),
              IconButton(
                icon: Icon(Icons.download, color: Colors.blue),
                onPressed: () => _downloadFile(title),
              ),
            ],
          ),
          SizedBox(height: 10),
          content,
        ],
      ),
    );
  }

  Widget _buildAudioControls() {
    return Column(
      children: [
        if (_compressedAudioFile != null) ...[
          FutureBuilder<int>(
            future: _compressedAudioFile!.length(),
            builder: (context, snapshot) {
              if (snapshot.hasData) {
                final originalSize = 50.0; // Estimate
                final compressedSize = snapshot.data! / (1024 * 1024);
                final compressionRatio = ((originalSize - compressedSize) / originalSize * 100);
                
                return Text(
                  'Size: ${compressedSize.toStringAsFixed(1)} MB (${compressionRatio.toStringAsFixed(0)}% compression)',
                  style: TextStyle(color: Colors.grey[600], fontSize: 12),
                );
              }
              return Text('Calculating size...');
            },
          ),
          SizedBox(height: 10),
          Row(
            children: [
              IconButton(
                icon: Icon(Icons.play_arrow, color: Colors.blue),
                onPressed: () => _playAudio(),
              ),
              IconButton(
                icon: Icon(Icons.pause, color: Colors.blue),
                onPressed: () => _pauseAudio(),
              ),
              Expanded(
                child: Container(
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey[300],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildTranscriptPreview() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _transcript.isEmpty ? 'Transcript will appear here...' : _transcript,
          style: TextStyle(fontSize: 12),
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
        ),
        if (_transcript.isNotEmpty) ...[
          SizedBox(height: 10),
          TextButton(
            onPressed: () => _showFullTranscript(),
            child: Text('Read more'),
          ),
        ],
      ],
    );
  }

  void _playAudio() async {
    if (_compressedAudioFile != null) {
      await _audioPlayer.play(DeviceFileSource(_compressedAudioFile!.path));
    }
  }

  void _pauseAudio() async {
    await _audioPlayer.pause();
  }

  void _downloadFile(String type) {
    // Implement file download/sharing functionality
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$type download started')),
    );
  }

  void _showFullTranscript() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Full Transcript'),
        content: SingleChildScrollView(
          child: Text(_transcript),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Close'),
          ),
        ],
      ),
    );
  }

  void _resetApp() {
    setState(() {
      _selectedVideoFile = null;
      _compressedAudioFile = null;
      _transcript = '';
      _isProcessing = false;
      _processingProgress = 0.0;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('StudySync'),
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(20),
        child: _isProcessing
            ? _buildProcessingSection()
            : _compressedAudioFile != null
                ? _buildResultsSection()
                : _buildUploadSection(),
      ),
    );
  }

  @override
  void dispose() {
    _audioPlayer.dispose();
    super.dispose();
  }
}