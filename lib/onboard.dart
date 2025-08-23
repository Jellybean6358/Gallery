// import 'package:flutter/material.dart';
// import 'package:permission_handler/permission_handler.dart';
// import 'package:shared_preferences/shared_preferences.dart';
// import 'pages/photos.dart'; // Adjust path if needed
//
// class OnboardingScreen extends StatefulWidget {
//   const OnboardingScreen({super.key});
//
//   @override
//   State<OnboardingScreen> createState() => _OnboardingScreenState();
// }
//
// class _OnboardingScreenState extends State<OnboardingScreen> {
//   final TextEditingController _nicknameController = TextEditingController();
//   bool _isNicknameEntered = false;
//   int _onboardingStep = 0; // 0 for nickname, 1 for permissions
//   String _nickname = '';
//
//   // Permission states
//   PermissionStatus _imagesPermissionStatus = PermissionStatus.denied;
//   PermissionStatus _videosPermissionStatus = PermissionStatus.denied;
//   PermissionStatus _cameraPermissionStatus = PermissionStatus.denied;
//   PermissionStatus _audioPermissionStatus = PermissionStatus.denied;
//
//   @override
//   void initState() {
//     super.initState();
//     _nicknameController.addListener(() {
//       setState(() {
//         _isNicknameEntered = _nicknameController.text.trim().isNotEmpty;
//       });
//     });
//   }
//
//   @override
//   void dispose() {
//     _nicknameController.dispose();
//     super.dispose();
//   }
//
//   Future<void> _requestPermission(Permission permission, Function(PermissionStatus) setStatus) async {
//     final status = await permission.request();
//     setStatus(status);
//     setState(() {}); // Rebuild to update UI based on status
//   }
//
//   bool get _areAllPermissionsGranted {
//     return _imagesPermissionStatus.isGranted &&
//         _videosPermissionStatus.isGranted &&
//         _cameraPermissionStatus.isGranted &&
//         _audioPermissionStatus.isGranted;
//   }
//
//   Future<void> _completeOnboarding() async {
//     final prefs = await SharedPreferences.getInstance();
//     await prefs.setBool('onboardingComplete', true);
//     await prefs.setString('userNickname', _nickname); // Save the nickname
//     Navigator.of(context).pushReplacement(
//       MaterialPageRoute(builder: (context) => const PhotosScreen(openCamera: () {  },)),
//     );
//   }
//
//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       appBar: AppBar(
//         title: const Text('Welcome!'),
//         centerTitle: true,
//       ),
//       body: Padding(
//         padding: const EdgeInsets.all(24.0),
//         child: _onboardingStep == 0 ? _buildNicknameStep() : _buildPermissionsStep(),
//       ),
//     );
//   }
//
//   Widget _buildNicknameStep() {
//     return Column(
//       mainAxisAlignment: MainAxisAlignment.center,
//       children: [
//         const Text(
//           'Let\'s get started! What should we call you?',
//           style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
//           textAlign: TextAlign.center,
//         ),
//         const SizedBox(height: 20),
//         TextField(
//           controller: _nicknameController,
//           decoration: const InputDecoration(
//             labelText: 'Enter your nickname',
//             border: OutlineInputBorder(),
//           ),
//           onChanged: (text) {
//             setState(() {
//               _nickname = text.trim();
//             });
//           },
//         ),
//         const SizedBox(height: 30),
//         Visibility(
//           visible: _isNicknameEntered,
//           child: ElevatedButton(
//             onPressed: () {
//               setState(() {
//                 _onboardingStep = 1; // Move to permissions step
//               });
//             },
//             style: ElevatedButton.styleFrom(
//               padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 15),
//             ),
//             child: const Text('Next', style: TextStyle(fontSize: 18)),
//           ),
//         ),
//       ],
//     );
//   }
//
//   Widget _buildPermissionsStep() {
//     return Column(
//       mainAxisAlignment: MainAxisAlignment.center,
//       children: [
//         const Text(
//           'We need a few permissions to get started:',
//           style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
//           textAlign: TextAlign.center,
//         ),
//         const SizedBox(height: 30),
//
//         // Images Permission
//         _buildPermissionTile(
//           permission: Permission.storage,
//           status: _imagesPermissionStatus,
//           onPressed: () => _requestPermission(Permission.photos, (s) => _imagesPermissionStatus = s),
//           description: 'Access  photos.',
//         ),
//         const SizedBox(height: 15),
//
//         _buildPermissionTile(
//           permission: Permission.videos,
//           status: _videosPermissionStatus,
//           onPressed: () => _requestPermission(Permission.videos, (s) => _videosPermissionStatus = s),
//           description: 'Access videos.',
//         ),
//         const SizedBox(height: 15),
//
//         // Camera Permission
//         _buildPermissionTile(
//           permission: Permission.camera,
//           status: _cameraPermissionStatus,
//           onPressed: () => _requestPermission(Permission.camera, (s) => _cameraPermissionStatus = s),
//           description: 'Take new photos and videos.',
//         ),
//         const SizedBox(height: 15),
//
//         // Audio Permission (for video recording)
//         _buildPermissionTile(
//           permission: Permission.microphone, // Use microphone for audio
//           status: _audioPermissionStatus,
//           onPressed: () => _requestPermission(Permission.microphone, (s) => _audioPermissionStatus = s),
//           description: 'Record audio for videos.',
//         ),
//         const SizedBox(height: 30),
//
//         Visibility(
//           visible: _areAllPermissionsGranted,
//           child: ElevatedButton(
//             onPressed: _completeOnboarding,
//             style: ElevatedButton.styleFrom(
//               padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 15),
//             ),
//             child: const Text('Continue to App', style: TextStyle(fontSize: 18)),
//           ),
//         ),
//       ],
//     );
//   }
//
//   Widget _buildPermissionTile({
//     required Permission permission,
//     required PermissionStatus status,
//     required VoidCallback onPressed,
//     required String description,
//   }) {
//     String statusText;
//     Color statusColor;
//     IconData statusIcon;
//     bool showButton = true;
//     VoidCallback? buttonAction = onPressed;
//     String buttonText = 'Grant Access';
//
//     if (status.isGranted) {
//       statusText = 'Granted';
//       statusColor = Colors.green;
//       statusIcon = Icons.check_circle;
//       showButton = false;
//     } else if (status.isDenied) {
//       statusText = 'Denied';
//       statusColor = Colors.orange;
//       statusIcon = Icons.warning;
//       //buttonText = 'Grant Access';
//     } else if (status.isPermanentlyDenied) {
//       statusText = 'Permanently Denied';
//       statusColor = Colors.red;
//       statusIcon = Icons.error;
//       buttonText = 'Open Settings';
//       buttonAction = () => openAppSettings(); // Link to app settings
//     } else if (status.isRestricted) { // iOS specific, often implies parental controls
//       statusText = 'Restricted';
//       statusColor = Colors.red;
//       statusIcon = Icons.lock;
//       showButton = false; // Cannot request programmatically
//     } else { // initial unknown or provisional
//       statusText = 'Not requested';
//       statusColor = Colors.grey;
//       statusIcon = Icons.help_outline;
//       //buttonText = 'Grant Access';
//     }
//
//     return Card(
//       elevation: 2,
//       margin: const EdgeInsets.symmetric(horizontal: 0, vertical: 5),
//       child: Padding(
//         padding: const EdgeInsets.all(16.0),
//         child: Column(
//           crossAxisAlignment: CrossAxisAlignment.start,
//           children: [
//             Text(
//               permission.toString().split('.').last.toUpperCase(), // e.g., STORAGE, CAMERA
//               style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
//             ),
//             const SizedBox(height: 5),
//             Text(description),
//             const SizedBox(height: 10),
//             Row(
//               children: [
//                 Icon(statusIcon, color: statusColor, size: 20),
//                 const SizedBox(width: 8),
//                 Text('Status: $statusText', style: TextStyle(color: statusColor)),
//                 const Spacer(),
//                 if (showButton && !status.isGranted && !status.isRestricted) // Don't show button if already granted or restricted
//                   ElevatedButton(
//                     onPressed: buttonAction,
//                     child: Text(buttonText),
//                   ),
//               ],
//             ),
//           ],
//         ),
//       ),
//     );
//   }
// }