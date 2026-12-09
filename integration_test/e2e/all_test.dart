// Runs every feature suite in one app build (much faster on device than
// building each file separately). Add each feature here as it lands.
import 'features/smoke_test.dart' as smoke;
import 'features/stopwatch_test.dart' as stopwatch;
import 'features/timer_test.dart' as timer; // needs mxclockd
import 'features/world_clock_test.dart' as world;
import 'features/alarm_test.dart' as alarm; // needs mxclockd
// import 'features/non_functional_test.dart' as nf;     // phase 5

void main() {
  smoke.main();
  stopwatch.main();
  timer.main();
  world.main();
  alarm.main();
}
