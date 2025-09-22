import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:http/http.dart' as http;

late List<CameraDescription> cameras;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  cameras = await availableCameras();
  runApp(MyApp());
}

class MyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Vision Guide',
      theme: ThemeData(primarySwatch: Colors.blue),
      home: CameraScreen(),
      debugShowCheckedModeBanner: false,
    );
  }
}

final FlutterTts flutterTts= FlutterTts();

class CameraScreen extends StatefulWidget {
  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> {

  late CameraController _controller;
  bool _isInitialized = false;
  Timer? _timer;
  bool isProcessing = false;

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  Future<void> _initCamera() async {
    try {
      _controller = CameraController(cameras[0], ResolutionPreset.medium);
      await _controller.initialize();
      if (mounted) {
        setState(() => _isInitialized = true);
      }
      flutterTts.setLanguage("en-us");
      flutterTts.setSpeechRate(0.5);

      // Start timer to capture frames automatically
      _timer = Timer.periodic(Duration(seconds: 2), (timer) {
        if (!isProcessing) {
          captureAndSend();
        }
      });

    } catch (e) {
      Fluttertoast.showToast(msg: "Camera init error: $e");
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _timer?.cancel();
    super.dispose();
  }

  Future<void> captureAndSend() async {
    if (!_controller.value.isInitialized) return;

    try {
      isProcessing = true;
      final XFile file = await _controller.takePicture();
      final File imageFile = File(file.path);

      var request = http.MultipartRequest(
        'POST',
        Uri.parse("http://10.0.2.2:5000/detect"),
      );

      request.files.add(await http.MultipartFile.fromPath('image', imageFile.path));
      var response = await request.send();

      if (response.statusCode == 200) {
        final resBody = await response.stream.bytesToString();
        final decoded = jsonDecode(resBody);
        final objects = decoded['detections'];
        print("resBody: $objects");

        if (objects != null && objects is List && objects.isNotEmpty) {
          final message = "${objects}";
          await flutterTts.speak(message);
        }
      } else {
        Fluttertoast.showToast(msg: "Detection failed!");
      }
    } catch (e) {
      print("ERROR: $e");
      Fluttertoast.showToast(msg: "Error: $e");
    } finally {
      isProcessing = false;
    }
  }

@override
Widget build(BuildContext context) {
  return Scaffold(
    appBar: AppBar(title: Text("Vision Guide")),
    body: _isInitialized
        ? CameraPreview(_controller) // Just full screen camera preview
        : Center(child: CircularProgressIndicator()),
  );
}

}
