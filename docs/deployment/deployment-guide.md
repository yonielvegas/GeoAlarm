# Guía de despliegue Android

Ejecutar desde `geoalarm_inicio` con el proyecto Android integrado. El `pubspec.yaml` observado declara Dart `>=3.8.0 <4.0.0`. Confirmar la versión de Flutter, el JDK y los niveles de SDK contra la configuración de la revisión que se va a compilar.

1. Comprobar herramientas, licencias y dispositivo.

   ```powershell
   flutter --version
   dart --version
   flutter doctor -v
   flutter devices
   adb devices -l
   ```

2. Ejecutar `flutter pub get` y aplicar el [plan de pruebas](../testing/test-plan.md). Revisar ID de aplicación, versión y firma configurada en Gradle. Guardar el almacén de claves y sus credenciales fuera del repositorio.
3. Generar y verificar el APK.

   ```powershell
   flutter build apk --release
   Get-FileHash -Algorithm SHA256 build/app/outputs/flutter-apk/app-release.apk
   adb -s ID_DISPOSITIVO install -r build/app/outputs/flutter-apk/app-release.apk
   ```

   Ejecutar desde la interfaz del dispositivo y comprobar que abre. Si una instalación anterior usa otra firma, confirmar antes de desinstalarla porque se perderán sus datos. Para el paquete que se entregue, registrar la verificación de firma con `apksigner verify --print-certs`.
4. Asociar APK, SHA-256, revisión, firma, resultados automatizados y estado de pruebas físicas a la entrega. Instalar el mismo APK en el dispositivo de demostración y revisar ubicación y notificaciones.

El APK de demostración se compiló y abrió en Android 16 emulado con el certificado Android Debug. Los detalles están en [resultados](../testing/test-results.md). [Guía oficial de Flutter para Android](https://docs.flutter.dev/deployment/android)
