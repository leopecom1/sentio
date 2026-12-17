# B2Better Empresas · app del programa de bienestar laboral

Segunda app hecha del mismo código que Sentio (`../sentio_app`, base v1.0.5). Es para cada persona
de una empresa (empleado o gerente): seguimiento de cómo se siente, del reloj y turnos con el psicólogo.
Recursos Humanos usa el panel web, nunca esta app.

- Paquete Android: `com.b2better.b2b` · Nombre visible: «B2Better Empresas» · minSdk 26
- Misma base (Supabase) y mismas claves públicas que la app de consumo; los datos del programa viven en
  tablas propias (`companies`, `company_*`, `b2b_*`) con sus reglas en `../supabase/b2b/`.
- Sin Firebase / OneSignal (sin push en esta versión). Sin comunidad, finanzas, metas ni gamificación visible.

## Flujo

Bienvenida → crear cuenta o entrar → unirse con el código de la empresa (nombre, código, permisos uno por uno)
→ Inicio (check-in de hoy, mi estado, accesos) · Diario · Herramientas · Yo.

## Pantallas propias (`lib/screens/b2b/`)

| Pantalla | Ruta | Qué hace |
| --- | --- | --- |
| `b2b_welcome_screen` | `/onboarding` | Qué es el programa y cómo entrar |
| `b2b_join_screen` | `/join` | Código de invitación + permisos (`b2b_join_company`) |
| `b2b_home_screen` | `/` | Check-in, mi estado, accesos |
| `b2b_status_screen` | `/mi-estado` | Tendencia y regla de cálculo a la vista |
| `b2b_consents_screen` | `/permisos` | Promedios · Reloj · Contacto del psicólogo |
| `b2b_wearable_screen` | `/reloj` | Apple Health / Health Connect (plugin `health`) y sueño a mano |
| `b2b_privacy_screen` | `/empresa` | Lo que ve y lo que nunca ve la empresa · salir del programa |
| `b2b_appointments_screen` | `/turnos` | Pedir y cancelar turno |
| `b2b_profile_screen` | `/profile` | Datos, accesos, cierre de sesión |

Servicios: `lib/services/b2b_service.dart` (habla con las funciones de la base) y
`lib/services/wearable_service.dart` (lectura del reloj; cada día queda resumido en una fila).

## Compilar

```bash
flutter pub get
flutter build apk --release   # firma de prueba si no existe android/key.properties
```

Pendiente de revisar en dispositivo: la lectura de sueño, variabilidad del ritmo cardíaco y ritmo en
reposo tanto en Apple Health como en Health Connect (el código sigue la documentación del plugin `health`
13.x, pero no se probó en un teléfono). iOS conserva todavía el bundle de Sentio: no se compiló.
