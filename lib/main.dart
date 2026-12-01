import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'features/contacts/data/firestore_contact_repository.dart';
import 'features/events/data/firestore_event_repository.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final imagePicker = ImagePickerPlatform.instance;
  if (imagePicker is ImagePickerAndroid) {
    imagePicker.useAndroidPhotoPicker = true;
  }
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  if (!kIsWeb) {
    const useDebugAppCheck = bool.fromEnvironment('APP_CHECK_DEBUG');
    const appCheckDebugToken = String.fromEnvironment('APP_CHECK_DEBUG_TOKEN');
    await FirebaseAppCheck.instance.activate(
      providerAndroid: useDebugAppCheck
          ? const AndroidDebugProvider(debugToken: appCheckDebugToken)
          : const AndroidPlayIntegrityProvider(),
      providerApple: useDebugAppCheck
          ? const AppleDebugProvider(debugToken: appCheckDebugToken)
          : const AppleAppAttestWithDeviceCheckFallbackProvider(),
    );
  }
  runApp(
    MasteryEmailApp(
      contactRepository: FirestoreContactRepository(),
      eventRepository: FirestoreEventRepository(),
    ),
  );
}
