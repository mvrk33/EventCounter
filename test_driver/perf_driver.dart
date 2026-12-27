import 'package:integration_test/integration_test_driver.dart';

/// Writes the results of integration_test/perf_test.dart to
/// build/perf_results.json.
Future<void> main() => integrationDriver(
      responseDataCallback: (Map<String, dynamic>? data) =>
          writeResponseData(data, testOutputFilename: 'perf_results'),
    );
