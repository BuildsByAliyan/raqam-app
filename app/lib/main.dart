import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

// ============================================================
//  FIREBASE (Backend)
// ============================================================
import 'boot.dart';
import 'demo/demo_backend.dart'; // farzi data, koi server nahi
import 'services/auth_service.dart'; // provides the shared `authService` instance

// ============================================================
//  SCREEN IMPORTS (All 14 Screens)
// ============================================================

// Auth Flow Screens
import 'screens/splash_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/welcome_screen.dart';
import 'screens/signup_screen.dart';
import 'screens/login_screen.dart';
import 'screens/forgot_password_screen.dart';
// import 'screens/otp_verification.dart'; // TEMP: disabled

// Main Dashboard & Core Screens
import 'screens/dashboard_home.dart';
import 'screens/invoice_list.dart';
import 'screens/stock_list.dart';
import 'screens/udhaar_book.dart';
import 'screens/new_invoice.dart';
import 'screens/invoice_preview.dart';
import 'screens/add_edit_item.dart';
import 'screens/contact_detail.dart';

// Utility Screens
import 'screens/settings.dart';
import 'screens/sales_analytics.dart';
import 'screens/ai_assistant.dart';

// ============================================================
//  APP CONSTANTS
// ============================================================

class AppConstants {
  static const String appName = 'RAQAM';
  static const String version = '1.0.0';
  
  // Route Names
  static const String routeSplash = '/';
  static const String routeOnboarding = '/onboarding';
  static const String routeWelcome = '/welcome';
  static const String routeSignup = '/signup';
  static const String routeLogin = '/login';
  static const String routeForgotPassword = '/forgot-password';
  static const String routeOtp = '/otp';
  static const String routeDashboard = '/dashboard';
  static const String routeInvoiceList = '/invoices';
  static const String routeStockList = '/stock';
  static const String routeUdhaarBook = '/udhaar';
  static const String routeNewInvoice = '/new-invoice';
  static const String routeInvoicePreview = '/invoice-preview';
  static const String routeAddEditItem = '/add-item';
  static const String routeContactDetail = '/contact';
  static const String routeSettings = '/settings';
  static const String routeAnalytics = '/analytics';
  static const String routeAIAssistant = '/ai-assistant';
}

// ============================================================
//  APP THEME
// ============================================================

class AppTheme {
  // Primary Colors
  static const Color primaryColor = Color(0xFFF7931E);
  static const Color backgroundColor = Color(0xFF0A0A0A);
  static const Color surfaceColor = Color(0xFF1A1A1A);
  static const Color borderColor = Color(0xFF2A2A2A);
  static const Color textPrimary = Color(0xFFFFFFFF);
  static const Color textSecondary = Color(0xFFAAAAAA);
  static const Color textDim = Color(0xFF666666);
  static const Color errorColor = Color(0xFFFF4444);
  static const Color successColor = Color(0xFF00CC66);
  static const Color warningColor = Color(0xFFFFB800);
  static const Color navBarColor = Color(0xFF0D0D0D);

  static ThemeData get darkTheme {
    return ThemeData(
      brightness: Brightness.dark,
      useMaterial3: true,
      scaffoldBackgroundColor: backgroundColor,
      fontFamily: GoogleFonts.plusJakartaSans().fontFamily,
      
      colorScheme: const ColorScheme.dark(
        primary: primaryColor,
        secondary: primaryColor,
        surface: surfaceColor,
        error: errorColor,
        onPrimary: Colors.black,
        onSecondary: Colors.black,
        onSurface: textPrimary,
        onError: Colors.white,
      ),
      
      appBarTheme: const AppBarTheme(
        backgroundColor: navBarColor,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: textPrimary,
        ),
        iconTheme: IconThemeData(
          color: primaryColor,
        ),
      ),
      
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: navBarColor,
        selectedItemColor: primaryColor,
        unselectedItemColor: textDim,
        type: BottomNavigationBarType.fixed,
        elevation: 0,
      ),
      
      cardTheme: CardThemeData(
        color: surfaceColor,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: borderColor),
        ),
      ),
      
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceColor,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: borderColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: borderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: primaryColor),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: errorColor),
        ),
        hintStyle: const TextStyle(
          fontSize: 14,
          color: textDim,
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      ),
      
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primaryColor,
          foregroundColor: Colors.black,
          minimumSize: const Size(double.infinity, 52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.5,
          ),
        ),
      ),
      
      dialogTheme: DialogThemeData(
        backgroundColor: surfaceColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: borderColor),
        ),
        titleTextStyle: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: textPrimary,
        ),
        contentTextStyle: const TextStyle(
          fontSize: 14,
          color: textSecondary,
        ),
      ),
      
      snackBarTheme: SnackBarThemeData(
        backgroundColor: surfaceColor,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        contentTextStyle: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: textPrimary,
        ),
      ),
      
      dividerTheme: const DividerThemeData(
        color: borderColor,
        thickness: 1,
        space: 1,
      ),
      
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: primaryColor,
        linearMinHeight: 4,
      ),
      
      tabBarTheme: const TabBarThemeData(
        labelColor: primaryColor,
        unselectedLabelColor: textDim,
        indicatorColor: primaryColor,
        dividerColor: borderColor,
      ),
    );
  }
}

// ============================================================
//  MAIN APP
// ============================================================

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // Fonts app ke andar hi hain, network se kuch nahi aata.
  GoogleFonts.config.allowRuntimeFetching = false;

  // Release build mein error wali jagah khali na rahe, wajah nazar aaye.
  ErrorWidget.builder =
      (details) => ErrorPanel(message: details.exceptionAsString());

  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  // UI foran dikhao; demo data BootScreen load karta hai.
  runApp(BootScreen(
    load: initDemoBackend,
    builder: (_) => const RaqamApp(),
  ));
}

class RaqamApp extends StatelessWidget {
  const RaqamApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      navigatorKey: NavigationHelper.navigatorKey,
      initialRoute: AppConstants.routeSplash,
      
      routes: {
        AppConstants.routeSplash: (context) => const SplashScreen(),
        AppConstants.routeOnboarding: (context) => const OnboardingScreen(),
        // Returning (already logged-in) users skip Welcome/Signup/Login
        // and land straight on the Dashboard — see _WelcomeGate below.
        AppConstants.routeWelcome: (context) => const _WelcomeGate(),
        AppConstants.routeSignup: (context) => SignupScreen(
              // Real Firebase signup — replaces the demo/fake credential check.
              onSignUp: (email, password) => authService.signUpWithEmail(
                email: email,
                password: password,
              ),
            ),
        AppConstants.routeLogin: (context) => LoginScreen(
              // Real Firebase login — replaces the demo/fake credential check.
              onLogin: (email, password) => authService.signInWithEmail(
                email: email,
                password: password,
              ),
            ),
        AppConstants.routeForgotPassword: (context) => ForgotPasswordScreen(
              // Real OTP-email + password-reset — Python backend,
              // see RAQAM_Backend_Integration_Guide.md Section 6.
              onSendCode: (email) => authService.sendPasswordResetOtp(email),
              onResetPassword: (email, code, newPassword) =>
                  authService.resetPasswordWithOtp(
                email: email,
                code: code,
                newPassword: newPassword,
              ),
            ),
        AppConstants.routeDashboard: (context) => const DashboardHomeScreen(),
        AppConstants.routeInvoiceList: (context) => const InvoiceListScreen(),
        AppConstants.routeStockList: (context) => const StockListScreen(),
        AppConstants.routeUdhaarBook: (context) => const UdhaarBookScreen(),
        AppConstants.routeNewInvoice: (context) => const NewInvoiceScreen(),
        // NOTE: routeAddEditItem is intentionally NOT registered here.
        // It's handled in onGenerateRoute below (it needs to read
        // isEditing/item from the navigation arguments) — a plain
        // MaterialApp.routes entry would always win over onGenerateRoute
        // for the same name and silently swallow those arguments.
        AppConstants.routeSettings: (context) => const SettingsScreen(),
        AppConstants.routeAnalytics: (context) => const SalesAnalyticsScreen(),
        AppConstants.routeAIAssistant: (context) => const AIAssistantScreen(),
      },
      
      onGenerateRoute: (settings) {
        // OTP Screen (requires phoneNumber parameter) - TEMP: disabled
        // if (settings.name == AppConstants.routeOtp) {
        //   final args = settings.arguments as Map<String, dynamic>?;
        //   final phoneNumber = args?['phoneNumber'] as String? ?? '';
        //   return MaterialPageRoute(
        //     builder: (context) => OtpVerificationScreen(
        //       phoneNumber: phoneNumber,
        //     ),
        //   );
        // }
        
        // Invoice Preview Screen (requires invoice ID)
        if (settings.name == AppConstants.routeInvoicePreview) {
          final args = settings.arguments as Map<String, dynamic>?;
          final invoiceId = args?['invoiceId'] as String? ?? 'NEW';
          return MaterialPageRoute(
            builder: (context) => InvoicePreviewScreen(
              invoiceId: invoiceId,
            ),
          );
        }
        
        // Contact Detail Screen (requires contact data)
        if (settings.name == AppConstants.routeContactDetail) {
          final args = settings.arguments as Map<String, dynamic>?;
          return MaterialPageRoute(
            builder: (context) => ContactDetailScreen(
              contact: args,
            ),
          );
        }
        
        // Add/Edit Item with editing mode
        if (settings.name == AppConstants.routeAddEditItem) {
          final args = settings.arguments as Map<String, dynamic>?;
          final isEditing = args?['isEditing'] as bool? ?? false;
          final item = args?['item'] as Map<String, dynamic>?;
          return MaterialPageRoute(
            builder: (context) => AddEditItemScreen(
              isEditing: isEditing,
              item: item,
            ),
          );
        }
        
        // Default: Show 404 screen
        return MaterialPageRoute(
          builder: (context) => const NotFoundScreen(),
        );
      },
    );
  }
}

// ============================================================
//  APP FLOW GATE — New vs. Returning User
// ============================================================
//  Both new and returning users always see Splash -> Onboarding
//  first (unchanged). Onboarding's "Get Started" / "Next" action
//  is expected to navigate to AppConstants.routeWelcome as before
//  — this gate intercepts that route and decides what comes next:
//
//   • New user (not logged in)  -> Welcome -> Signup/Login -> Dashboard
//   • Returning user (logged in)-> straight to Dashboard
//
//  This keeps onboarding_screen.dart untouched: it can keep
//  pushing '/welcome' exactly as it does today.
// ============================================================

class _WelcomeGate extends StatefulWidget {
  const _WelcomeGate();

  @override
  State<_WelcomeGate> createState() => _WelcomeGateState();
}

class _WelcomeGateState extends State<_WelcomeGate> {
  @override
  Widget build(BuildContext context) {
    // Real login state comes from Firebase (authService.currentUser),
    // not a manually-set SharedPreferences flag — this matches
    // splash_screen.dart's logic and can't fall out of sync with it.
    // (No async check needed: Firebase.initializeApp() in main() has
    // already finished by the time any screen builds, so currentUser
    // is immediately reliable here.)
    final isLoggedIn = authService.currentUser != null;

    if (isLoggedIn) {
      // Returning, already-active user: skip Welcome/Signup/Login.
      return const DashboardHomeScreen();
    }
    // New / logged-out user: continue the normal onboarding funnel.
    return const WelcomeScreen();
  }
}

// ============================================================
//  404 NOT FOUND SCREEN
// ============================================================

class NotFoundScreen extends StatelessWidget {
  const NotFoundScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundColor,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 100,
                height: 100,
                decoration: BoxDecoration(
                  color: AppTheme.surfaceColor,
                  borderRadius: BorderRadius.circular(30),
                  border: Border.all(color: AppTheme.borderColor),
                ),
                child: const Icon(
                  Icons.error_outline_rounded,
                  color: AppTheme.warningColor,
                  size: 50,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Page Not Found',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'The requested screen does not exist',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  color: AppTheme.textDim,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 32),
              GestureDetector(
                onTap: () {
                  Navigator.of(context).pushReplacementNamed(
                    AppConstants.routeDashboard,
                  );
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryColor,
                    borderRadius: BorderRadius.circular(30),
                  ),
                  child: Text(
                    'Go to Dashboard',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: Colors.black,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
//  NAVIGATION HELPER (Optional)
// ============================================================

class NavigationHelper {
  static final GlobalKey<NavigatorState> navigatorKey = 
      GlobalKey<NavigatorState>();
  
  static BuildContext get context => navigatorKey.currentContext!;
  
  static Future<T?> pushNamed<T>(
    String routeName, {
    Object? arguments,
  }) {
    return navigatorKey.currentState!.pushNamed<T>(
      routeName,
      arguments: arguments,
    );
  }
  
  static void pop<T extends Object?>([T? result]) {
    navigatorKey.currentState!.pop(result);
  }
}