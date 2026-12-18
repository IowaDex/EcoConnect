import '../../driver/models/truck_crew_role.dart';
import '../models/user.dart';

/// The screen a restored session opens on.
///
/// Kept outside `app.dart` so the entry panel can offer "Continue as …" for a
/// session that already exists without importing the router (and without a
/// second copy of this table drifting away from the redirect's).
String homeForRole(UserRole role, {TruckCrewRole? crewRole}) => switch (role) {
  UserRole.admin => '/admin-dashboard',
  // A driver already owns a truck, so the dashboard opens straight away.
  // A guide has no plate of his own: he starts on the fleet list and taps the
  // truck he is riding today.
  UserRole.driver =>
    crewRole == TruckCrewRole.guide ? '/driver-trucks' : '/driver',
  UserRole.iswim => '/iswim',
  UserRole.cityHall => '/cityhall',
  UserRole.districtOfficer => '/district-officer',
  UserRole.user => '/user',
};
