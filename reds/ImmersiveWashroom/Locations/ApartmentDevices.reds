module TransmogEX.Locations

import TransmogEX.Diagnostics.Info

private class ApartmentDeviceTracker extends ScriptableService {
  private cb func OnLoad() {
    let callbacks = GameInstance.GetCallbackSystem();
    callbacks.RegisterCallback(n"Entity/AfterAttach", this, n"OnToiletAttached")
      .AddTarget(EntityTarget.Type(n"Toilet"));
  }

  private cb func OnToiletAttached(event: ref<EntityLifecycleEvent>) {
    let toilet = event.GetEntity() as Toilet;
    if IsDefined(toilet) {
      let devices = ApartmentDevices.Get(toilet.GetGame());
      if IsDefined(devices) {
        devices.TrackToilet(toilet);
      }
    }
  }
}

private class ApartmentFlushTarget {
  public let toilet: wref<Toilet>;
  public let apartment: CName;
  public let interaction: wref<InteractionComponent>;
  public let suspended: Bool;
  public let used: Bool;
}

public class ApartmentDevices extends LocationPromptHost {
  private let seatedPlayer: wref<PlayerPuppet>;
  private let sitConfirmed: Bool;
  private let exitRequested: Bool;
  private let toiletsEnabled: Bool;
  private let reportedMissingSeatAssets: Bool;
  private let handles: array<EntityID>;
  private let redressAvailable: Bool;
  private let redressRequested: Bool;
  private let seatStarted: Bool;
  private let seatGroup: CName;
  private let seatReturnPosition: Vector4;
  private let seatReturnRotation: EulerAngles;
  private let seatFloor: Float;
  private let seatTraceNext: Float;
  private let seatTraceSamples: Int32;
  private let seatApproach: Vector4;
  private let seatFacing: Quaternion;
  private let seatDepartureTarget: Vector4;
  private let seatDepartureUntil: Float;
  private let seatDepartureIssued: Bool;
  private let seatExitSent: Bool;
  private let seatExitPlaced: Bool;
  private let seatExitClothingReady: Bool;
  private let seatCoverStarted: Bool;
  private let seatClothingReady: Bool;
  private let seatUsesNorthsideApproach: Bool;
  private let bathroomFade: ref<BathroomFade>;
  private let seatAlignmentReady: Bool;
  private let seatApproachIssued: Bool;
  private let seatTurnIssued: Bool;
  private let seatAlignmentUntil: Float;
  private let seatCompleted: Bool;
  private let seatRequestedAt: Float;
  private let seatPhaseAt: Float;
  private let seatStableAt: Float;
  private let seatEntryStopping: Bool;
  private let seatOwnedWorkspot: Bool;
  private let bathroomShot: ref<BathroomShot>;
  private let shotPlayer: wref<PlayerPuppet>;
  private let shotForToilet: Bool;
  private let seatRoot: Vector4;
  private let washroomPresenceReady: Bool;
  private let washroomApartment: CName;
  private let flushTargets: array<ref<ApartmentFlushTarget>>;
  public static func ToiletIcon() -> TweakDBID {
    let toilet = t"ChoiceCaptionParts.ToiletIcon";
    return IsDefined(TweakDBInterface.GetChoiceCaptionIconPartRecord(toilet))
      ? toilet : t"ChoiceCaptionParts.UseIcon";
  }

  public static func Get(game: GameInstance) -> ref<ApartmentDevices> =
    GameInstance.GetScriptableSystemsContainer(game).Get(n"TransmogEX.Locations.ApartmentDevices") as ApartmentDevices;

  public func InvalidateBathroomFixtures() {
    this.refreshFixtures = true;
  }

  // Keep the device entry point for existing prompt consumers.

  private static func SeatMarker() -> ResRef =
    r"transmogex\\bathroom\\seat.ent";

  // Forward displacement of both authored standing endpoints.

  private static func SeatStandDistance() -> Float = 0.60;

  private static func SeatTag(apartment: CName) -> CName =
    StringToName("TXEX_Bench_" + NameToString(apartment));

  private func CheckSeatAssets() -> Bool {
    let depot = GameInstance.GetResourceDepot();
    for path in [ApartmentDevices.SeatMarker(), r"transmogex\\bathroom\\seat.workspot",
      r"base\\animations\\quest\\main_quests\\part1\\q103\\q103_03_rogue\\body\\q103_03_rogue__player_male.anims"] {
      if !depot.ResourceExists(path) {
        if !this.reportedMissingSeatAssets {
          Info("Toilet", s"missing bathroom asset \(path)");
          this.reportedMissingSeatAssets = true;
        }
        return false;
      }
    }
    return true;
  }

  private func HasActiveApartmentWork() -> Bool =
    !this.washroomPresenceReady || IsNameValid(this.washroomApartment) || this.HasPendingSeat();

  private func AllowsWashroomWork(apartment: CName) -> Bool =
    !this.washroomPresenceReady || Equals(apartment, this.washroomApartment) || Equals(apartment, this.seatGroup);

  protected func AllowsFixtureWork(fixture: ref<LocationInfo>) -> Bool =
    !Equals(fixture.owner, n"TXEX") || this.AllowsWashroomWork(fixture.group);

  protected func ShowsDeviceMarker(fixture: ref<LocationInfo>, position: Vector4) -> Bool {
    if !this.IsDeviceFixture(fixture) {
      return false;
    }
    if fixture.kind == 4 && !this.redressAvailable {
      return false;
    }
    if this.activatedDevice == fixture && this.SeatTime() < this.activatedDeviceUntil {
      return false;
    }
    if fixture.kind == 3 {
      if Equals(this.seatGroup, fixture.group) {
        return false;
      }
      let target = this.FindFlushTarget(fixture.group);
      if IsDefined(target) {
        let state = target.toilet.GetDevicePS();
        if IsDefined(state) && state.TXEX_IsFlushing() {
          return false;
        }
      }
    }
    // Limit through-wall pins to the nearby apartment footprint and floor.
    let minX = fixture.position.X;
    let maxX = minX;
    let minY = fixture.position.Y;
    let maxY = minY;
    let floor = fixture.position.Z;
    for other in this.fixtures {
      if Equals(other.owner, n"TXEX") && Equals(other.group, fixture.group) {
        minX = MinF(minX, other.position.X);
        maxX = MaxF(maxX, other.position.X);
        minY = MinF(minY, other.position.Y);
        maxY = MaxF(maxY, other.position.Y);
        if other.kind == 3 {
          floor = other.position.Z;
        }
      }
    }
    let margin = 2.0;
    return position.X >= minX - margin && position.X <= maxX + margin
      && position.Y >= minY - margin && position.Y <= maxY + margin
      && position.Z >= floor - 0.8 && position.Z <= floor + 2.0;
  }

  private func MarkDeviceAction(fixture: ref<LocationInfo>) {
    // Cover instant actions and the gap before a queued flush starts.
    this.activatedDevice = fixture;
    this.activatedDeviceUntil = this.SeatTime() + 0.35;
  }

  private func EnsureSeatMarker(entities: ref<DynamicEntitySystem>, fixture: ref<LocationInfo>) {
    let tag = ApartmentDevices.SeatTag(fixture.group);
    if entities.IsPopulated(tag) {
      return;
    }
    let spec = new DynamicEntitySpec();
    spec.templatePath = ApartmentDevices.SeatMarker();
    let floor: Vector4;
    let facing = this.SeatFacingForFixture(fixture);
    let approach = this.SeatStandingPoint(fixture, facing);
    if !this.FindStandingFloor(approach, 0.55, floor) || AbsF(floor.Z - fixture.animation.position.Z) > 0.22 {
      return;
    }
    spec.position = this.SeatRootForFixture(fixture);
    spec.orientation = facing;
    spec.tags = [tag];
    spec.alwaysSpawned = true;
    spec.active = true;
    let id = entities.CreateEntity(spec);
    if EntityID.IsDefined(id) {
      ArrayPush(this.handles, id);
    }
  }

  // The three uncalibrated roots at fixture origin inherit an animation
  // rotation opposite the prompt-side floor. Use the fixture's outward
  // rotation for those roots. H10 and Glen have separately authored roots.

  private func SeatFacingForFixture(fixture: ref<LocationInfo>) -> Quaternion {
    let facing = fixture.animation.orientation;
    let group = fixture.group;
    if (Equals(group, n"Northside") || Equals(group, n"Japantown") || Equals(group, n"CorpoPlaza"))
      && Vector4.Distance(fixture.animation.position, fixture.position) < 0.001
      && Vector4.Dot(Quaternion.GetForward(facing), Quaternion.GetForward(fixture.orientation)) < -0.999 {
      return fixture.orientation;
    }
    return facing;
  }

  // The Northside stock bowl has an upright seat. Its shared 0.60 m
  // endpoint fails the floor test. Use a standing point observed in the
  // December 28 trace for the stock root. Calibrated roots retain their offset.

  private func SeatStandingPoint(fixture: ref<LocationInfo>, facing: Quaternion) -> Vector4 {
    if this.UsesNorthsideApproach(fixture) {
      return ApartmentDevices.NorthsideStandingPoint();
    }
    let approach = fixture.animation.position + Quaternion.GetForward(facing) * ApartmentDevices.SeatStandDistance();
    approach.W = 1.0;
    return approach;
  }

  private func UsesNorthsideApproach(fixture: ref<LocationInfo>) -> Bool =
    Equals(fixture.group, n"Northside")
    && Vector4.Distance(fixture.animation.position, fixture.position) < 0.001
    && Vector4.Dot(Quaternion.GetForward(fixture.animation.orientation), Quaternion.GetForward(fixture.orientation)) < -0.999;

  private func SeatRootForFixture(fixture: ref<LocationInfo>) -> Vector4 {
    let root = fixture.animation.position;
    if this.UsesNorthsideApproach(fixture) {
      // The stock mesh origin is behind the upright seat. The bowl rim
      // spans 0.29–0.79 m along fixture forward. Center the held pose over
      // that interval and retain the workspot's floor-level vertical origin.
      // Explicitly calibrated poses already supply a complete root.
      root += Quaternion.GetForward(fixture.orientation) * 0.54;
    }
    return root;
  }

  private static func NorthsideStandingPoint() -> Vector4 =
    new Vector4(-1506.4128, 2226.7417, 22.2000, 1.0);

  public func FindStandingFloor(position: Vector4, distance: Float, out floor: Vector4) -> Bool {
    let spatial = GameInstance.GetSpatialQueriesSystem(this.GetGameInstance());
    let trace: TraceResult;
    let start = position + new Vector4(0.0, 0.0, 0.18, 0.0);
    let end = position - new Vector4(0.0, 0.0, distance, 0.0);
    if !spatial.SyncRaycastByCollisionGroup(start, end, n"Static", trace, true, false)
      && !spatial.SyncRaycastByCollisionGroup(start, end, n"Terrain", trace, true, false) {
      return false;
    }
    if trace.normal.Z < 0.70 {
      return false;
    }
    floor = Vector4.Vector3To4(trace.position);
    floor.W = 1.0;
    return true;
  }

  private func ClearMarkers() {
    let entities = GameInstance.GetDynamicEntitySystem();
    if IsDefined(entities) {
      for id in this.handles {
        entities.DeleteEntity(id);
      }
    }
    ArrayClear(this.handles);
  }

  public func TrackToilet(toilet: ref<Toilet>) {
    let component = toilet.FindComponentByName(n"interaction") as InteractionComponent;
    let locations = LocationSystem.Get(this.GetGameInstance());
    if !IsDefined(component) || !IsDefined(locations) {
      return;
    }
    for recorded in this.flushTargets {
      if recorded.toilet == toilet {
        return;
      }
    }
    for apartment in [n"H10", n"Japantown"] {
      let fixture = locations.GetApartmentLocation(apartment, n"Toilet");
      if IsDefined(fixture) && Vector4.Distance(toilet.GetWorldPosition(), fixture.position) < 0.75 {
        let target = new ApartmentFlushTarget();
        target.apartment = apartment;
        target.toilet = toilet;
        target.interaction = component;
        ArrayPush(this.flushTargets, target);
        return;
      }
    }
  }

  private func FindFlushTarget(apartment: CName) -> ref<ApartmentFlushTarget> {
    for target in this.flushTargets {
      if Equals(target.apartment, apartment) && IsDefined(target.toilet) && target.suspended {
        return target;
      }
    }
    return null;
  }

  public func OwnsFlushPrompt(toilet: ref<Toilet>) -> Bool {
    if !this.toiletsEnabled {
      return false;
    }
    for target in this.flushTargets {
      if target.toilet == toilet {
        return target.suspended;
      }
    }
    return false;
  }

  private func SuspendNativeFlushPrompts() {
    for target in this.flushTargets {
      let shouldSuspend = this.AllowsWashroomWork(target.apartment);
      if IsDefined(target.interaction) && NotEquals(shouldSuspend, target.suspended) {
        target.interaction.Toggle(!shouldSuspend);
        target.suspended = shouldSuspend;
        Info("Toilet", NameToString(target.apartment) + (shouldSuspend ? " stock prompt suspended" : " stock prompt restored"));
      }
    }
  }

  private func RestoreNativeFlushPrompts() {
    for target in this.flushTargets {
      if IsDefined(target.interaction) && target.suspended {
        target.interaction.Toggle(true);
      }
      target.suspended = false;
    }
  }

  private func ShowStandChoice() -> Bool = this.sitConfirmed && !this.exitRequested && IsDefined(this.seatedPlayer);

  private func ShowShowerExit() -> Bool {
    let shower = StandaloneShower.Get();
    return IsDefined(shower) && shower.CanLeave();
  }

  public func GetStandaloneShower() -> ref<StandaloneShower> = StandaloneShower.Get();

  public func CanStartShower() -> Bool = this.HasActiveApartmentWork();

  private func ShowerActive() -> Bool {
    let shower = StandaloneShower.Get();
    return IsDefined(shower) && shower.Active();
  }

  protected func OwnsExitChoice() -> Bool = this.ShowStandChoice() || this.ShowShowerExit();

  public func RefreshShowerPrompt() {
    // Retain the normal TransmogEX hub routing and leave row input selection.
    this.hub.id = -72031;
    this.cursor = 0;
    this.RefreshPrompt();
  }

  public func SetRedressAvailable(available: Bool) {
    this.redressAvailable = available;
  }

  public func TakeRedressRequest() -> Bool {
    let requested = this.redressRequested;
    this.redressRequested = false;
    return requested;
  }

  public func CanOfferSeat() -> Bool = this.toiletsEnabled && !this.HasPendingSeat();

  public func StartToilet(player: ref<PlayerPuppet>, apartment: CName) {
    let game = this.GetGameInstance();
    let spots = GameInstance.GetWorkspotSystem(game);
    let fixture = LocationSystem.Get(game).GetApartmentLocation(apartment, n"Toilet");
    if !IsDefined(player) || !IsDefined(fixture) || !this.CanOfferSeat() || spots.IsActorInWorkspot(player)
      || player.IsDead() || player.IsInCombat() || Vector4.Distance(player.GetWorldPosition(), fixture.prompt.position) > 2.25 {
      Info("Toilet", NameToString(apartment) + " seat selection declined because V is unavailable or out of range");
      return;
    }
    let standing = player.GetWorldPosition();
    let floor: Vector4;
    if !this.FindStandingFloor(standing, 0.40, floor) {
      Info("Toilet", NameToString(apartment) + " seat selection declined because V has no floor beneath them");
      return;
    }
    this.seatGroup = apartment;
    this.seatedPlayer = player;
    this.seatReturnPosition = standing;
    this.seatReturnPosition.Z = floor.Z + 0.08;
    this.seatReturnRotation = Quaternion.ToEulerAngles(player.GetWorldOrientation());
    this.seatAlignmentReady = false;
    this.seatApproachIssued = false;
    this.seatTurnIssued = false;
    this.seatAlignmentUntil = 0.0;
    this.seatCompleted = false;
    this.seatRequestedAt = this.SeatTime();
    this.seatPhaseAt = this.seatRequestedAt;
    this.seatStableAt = 0.0;
    this.seatEntryStopping = false;
    this.seatOwnedWorkspot = false;
    this.seatDepartureUntil = 0.0;
    this.seatDepartureIssued = false;
    this.seatExitSent = false;
    this.seatExitPlaced = false;
    this.seatExitClothingReady = false;
    this.seatCoverStarted = false;
    this.seatClothingReady = false;
    this.seatUsesNorthsideApproach = this.UsesNorthsideApproach(fixture);
    this.seatRoot = this.SeatRootForFixture(fixture);
    this.seatApproach = standing;
    this.sitConfirmed = false;
    this.exitRequested = false;
    this.focused = null;
    this.hub.id = -72031;
    this.cursor = 0;
    this.BuildPrompt();
    player.RegisterInputListener(this, n"TXEX_LeaveToilet");
    let fixturePosition = fixture.position;
    let prompt = fixture.prompt.position;
    this.TraceSeat(s"requested; fixture (\(fixturePosition.X), \(fixturePosition.Y), \(fixturePosition.Z)), prompt (\(prompt.X), \(prompt.Y), \(prompt.Z))");
  }

  private func TryStartSeat() {
    if !IsDefined(this.seatedPlayer) || this.seatStarted || this.exitRequested || !this.toiletsEnabled {
      return;
    }
    let game = this.GetGameInstance();
    let spots = GameInstance.GetWorkspotSystem(game);
    if spots.IsActorInWorkspot(this.seatedPlayer) {
      return;
    }
    let entities = GameInstance.GetDynamicEntitySystem();
    let id = entities.GetTaggedID(ApartmentDevices.SeatTag(this.seatGroup));
    let device = entities.GetEntity(id) as GameObject;
    if !IsDefined(device) || !IsDefined(device.FindComponentByName(n"TXEX_Seat")) {
      return;
    }
    let root = device.GetWorldPosition();
    if AbsF(root.Z - this.seatReturnPosition.Z) > 0.55 || Vector4.Distance(root, this.seatReturnPosition) > 3.0 {
      Info("Toilet", NameToString(this.seatGroup) + " seat root is outside the standing floor");
      this.ClearSeat();
      return;
    }
    if !this.seatAlignmentReady && !this.PrepareSeatApproach(device) {
      this.ClearSeat();
      return;
    }
    let ready = !this.SeatAlignmentMoving() && this.IsAtSeatApproach(this.seatedPlayer.GetWorldPosition());
    if !ready {
      return;
    }
    if !this.seatCoverStarted {
      this.seatCoverStarted = true;
      this.CoverBathroom();
    }
    if !this.SeatNeedsClothing() || !this.seatClothingReady || this.SeatHeading(this.seatedPlayer) < 0.96 {
      return;
    }
    this.seatRoot = root;
    this.seatFloor = this.seatApproach.Z;
    this.SetBathroomShot(this.seatedPlayer, true);
    this.TickBathroomShot();
    if !this.BathroomViewReady() {
      return;
    }
    this.PlaySeat(device);
  }

  private func SeatTime() -> Float = EngineTime.ToFloat(GameInstance.GetSimTime(this.GetGameInstance()));

  private func TraceSeat(step: String) {
    let position = this.seatedPlayer.GetWorldPosition();
    let facing = Quaternion.GetForward(this.seatedPlayer.GetWorldOrientation());
    let elapsed = this.SeatTime() - this.seatRequestedAt;
    let root = this.seatRoot;
    let approach = this.seatApproach;
    let trace = NameToString(this.seatGroup)
      + s" +\(elapsed)s \(step); V (\(position.X), \(position.Y), \(position.Z)), heading (\(facing.X), \(facing.Y)), approach (\(approach.X), \(approach.Y), \(approach.Z)), root (\(root.X), \(root.Y), \(root.Z))";
    this.TXEX_LogToiletTrace(trace);
    Info("Toilet", trace);
  }

  private func PlaySeat(device: ref<GameObject>) {
    this.seatStarted = true;
    this.seatOwnedWorkspot = false;
    this.seatPhaseAt = this.SeatTime();
    this.seatStableAt = 0.0;
    this.seatTraceNext = this.seatPhaseAt;
    this.seatTraceSamples = 5;
    this.TraceSeat("binding held toilet pose after camera setup");
    GameInstance.GetWorkspotSystem(this.GetGameInstance()).PlayInDeviceSimple(
      device, this.seatedPlayer, true, n"TXEX_Seat", n"TXEX_Seat", n"", 0.0, WorkspotSlidingBehaviour.PlayAtResourcePosition);
  }

  private func PrepareSeatApproach(device: ref<GameObject>) -> Bool {
    let facing = device.GetWorldOrientation();
    let approach = this.seatUsesNorthsideApproach ? ApartmentDevices.NorthsideStandingPoint()
      : device.GetWorldPosition() + Quaternion.GetForward(facing) * ApartmentDevices.SeatStandDistance();
    approach.W = 1.0;
    let floor: Vector4;
    if !this.FindStandingFloor(approach, 0.55, floor) || AbsF(floor.Z - (this.seatReturnPosition.Z - 0.08)) > 0.16 {
      this.TraceSeat(s"approach has no matching floor at (\(approach.X), \(approach.Y), \(approach.Z))");
      return false;
    }
    if !this.SeatPathClear(this.seatReturnPosition, floor, Quaternion.GetRight(facing)) {
      this.TraceSeat(s"approach path blocked at (\(floor.X), \(floor.Y), \(floor.Z))");
      return false;
    }
    this.seatApproach = floor;
    this.seatFacing = facing;
    this.seatAlignmentReady = true;
    return true;
  }

  private func SeatPathClear(start: Vector4, end: Vector4, right: Vector4) -> Bool {
    if Vector4.Distance(start, end) <= 0.20 {
      return true;
    }
    let spatial = GameInstance.GetSpatialQueriesSystem(this.GetGameInstance());
    let trace: TraceResult;
    let up = new Vector4(0.0, 0.0, 0.50, 0.0);
    for side in [-0.18, 0.0, 0.18] {
      let offset = up + right * side;
      if spatial.SyncRaycastByCollisionGroup(start + offset, end + offset, n"Static", trace, true, false) {
        return false;
      }
    }
    return true;
  }

  private func SeatAlignmentMoving() -> Bool =
    EngineTime.ToFloat(GameInstance.GetSimTime(this.GetGameInstance())) < this.seatAlignmentUntil;

  private func IsAtSeatApproach(position: Vector4) -> Bool {
    let offset = position - this.seatApproach;
    // Capsule collision can stop V short of the exact point. Check the floor and approach separately.
    return offset.X * offset.X + offset.Y * offset.Y <= 0.28 * 0.28 && AbsF(offset.Z) <= 0.23;
  }

  private func SeatHeading(player: ref<GameObject>) -> Float {
    let forward = Quaternion.GetForward(player.GetWorldOrientation());
    let facing = Quaternion.GetForward(this.seatFacing);
    return forward.X * facing.X + forward.Y * facing.Y;
  }

  public func ApplySeatAlignment(player: ref<GameObject>, context: ref<StateContext>) {
    if !this.seatAlignmentReady || !IsDefined(this.seatedPlayer)
      || player != this.seatedPlayer || this.SeatAlignmentMoving()
      || IsDefined(context.GetTemporaryScriptableParameter(n"adjustTransform")) {
      return;
    }
    if this.seatDepartureUntil > 0.0 && !this.seatDepartureIssued {
      let departure = new AdjustTransformWithDurations();
      departure.SetPosition(this.seatDepartureTarget);
      departure.SetRotation(this.seatFacing);
      departure.SetSlideDuration(Vector4.Distance(player.GetWorldPosition(), this.seatDepartureTarget) / 1.15);
      departure.SetRotationDuration(0.15);
      this.seatDepartureIssued = true;
      context.SetTemporaryScriptableParameter(n"adjustTransform", departure, true);
      return;
    }
    if this.seatStarted || this.exitRequested {
      return;
    }
    let position = player.GetWorldPosition();
    let now = EngineTime.ToFloat(GameInstance.GetSimTime(this.GetGameInstance()));
    let request = new AdjustTransformWithDurations();
    if !this.IsAtSeatApproach(position) {
      if this.seatApproachIssued {
        return;
      }
      let direction = this.seatApproach - position;
      direction.Z = 0.0;
      direction.W = 0.0;
      let duration = MaxF(Vector4.Length(direction) / 1.15, 0.25);
      request.SetPosition(this.seatApproach);
      request.SetSlideDuration(duration);
      let heading = Vector4.Length(direction) > 0.05
        ? Quaternion.BuildFromDirectionVector(Vector4.Normalize(direction), Vector4.UP())
        : player.GetWorldOrientation();
      request.SetRotation(heading);
      request.SetRotationDuration(0.25);
      this.seatApproachIssued = true;
      this.seatAlignmentUntil = now + duration;
      this.TraceSeat("approaching standing point");
    } else {
      if this.seatTurnIssued || !this.seatCoverStarted || !this.BathroomCovered() {
        return;
      }
      request.SetPosition(new Vector4(0.0, 0.0, 0.0, 0.0));
      request.SetSlideDuration(-1.0);
      request.SetRotation(this.seatFacing);
      request.SetRotationDuration(0.60);
      this.seatTurnIssued = true;
      this.seatAlignmentUntil = now + 0.60;
      this.TraceSeat("turning to face away from the bowl");
    }
    context.SetTemporaryScriptableParameter(n"adjustTransform", request, true);
  }

  public func HasPendingSeat() -> Bool = IsNameValid(this.seatGroup);

  public func CoverBathroom() {
    if !IsDefined(this.bathroomFade) {
      this.bathroomFade = new BathroomFade();
    }
    this.bathroomFade.Cover(this.SeatTime());
  }

  public func RevealBathroom() {
    if IsDefined(this.bathroomFade) {
      this.bathroomFade.Reveal(this.SeatTime());
    }
  }

  public func RevealBathroomAfterCut() {
    if IsDefined(this.bathroomFade) {
      this.bathroomFade.Reveal(this.SeatTime(), true);
    }
  }

  /// CET reports a real outfit change while the scene is still covered.
  /// Getting ready takes longer than putting the previous outfit back on.

  public func HoldBathroomForClothing(redressing: Bool) {
    if IsDefined(this.bathroomFade) {
      this.bathroomFade.Hold(this.SeatTime(), redressing ? 0.55 : 1.00);
    }
  }

  public func BathroomCovered() -> Bool = !IsDefined(this.bathroomFade) || this.bathroomFade.Covered();

  public func BathroomViewReady() -> Bool = IsDefined(this.bathroomShot) && this.bathroomShot.Ready();

  public func BathroomViewFailed() -> Bool = IsDefined(this.bathroomShot) && this.bathroomShot.Failed();

  public func TickBathroomFade() {
    if IsDefined(this.bathroomFade) {
      this.bathroomFade.Tick(this.SeatTime());
    }
  }

  public func SeatNeedsClothing() -> Bool =
    this.HasPendingSeat() && this.seatCoverStarted && !this.seatStarted && !this.exitRequested && this.BathroomCovered();

  public func ConfirmSeatClothing() {
    this.seatClothingReady = true;
  }

  public func SeatNeedsExitClothing() -> Bool =
    this.HasPendingSeat() && this.seatCompleted && !this.seatExitClothingReady;

  public func ConfirmSeatExitClothing() {
    this.seatExitClothingReady = true;
  }

  public func SetBathroomShot(player: ref<PlayerPuppet>, toilet: Bool) {
    this.shotPlayer = player;
    this.shotForToilet = toilet;
  }

  public func TickBathroomShot(opt immediate: Bool) -> Bool {
    let player = this.shotPlayer;
    if !IsDefined(player) || this.shotForToilet && (!this.HasPendingSeat() || this.seatExitSent) {
      if IsDefined(this.bathroomShot) {
        if immediate {
          this.bathroomShot.Close(true);
          this.bathroomShot = null;
          return false;
        }
        this.bathroomShot.Update(null, false, false);
        return this.bathroomShot.HasEntity();
      }
      return false;
    }
    if !IsDefined(this.bathroomShot) {
      this.bathroomShot = new BathroomShot();
    }
    if this.shotForToilet {
      this.bathroomShot.Update(player, true, true, this.seatRoot, this.seatFacing, this.seatStarted, this.sitConfirmed);
    } else {
      let shower = StandaloneShower.Get();
      this.bathroomShot.Update(player, true, false, shower.CameraRoot(), shower.CameraFacing(),
        shower.PoseRequested(), shower.CanLeave());
    }
    this.bathroomShot.TickInput(this);
    return true;
  }

  public func CurrentSeatApartment() -> CName = this.seatGroup;

  public func OnSeatWorkspotStarted(player: ref<PlayerPuppet>, event: ref<WorkspotStartedEvent>) {
    if !ArrayContains(event.tags, n"TXEX_BathroomSeat") {
      return;
    }
    if this.seatStarted && player == this.seatedPlayer {
      this.seatOwnedWorkspot = true;
      this.TraceSeat("workspot start acknowledged");
    } else {
      GameInstance.GetWorkspotSystem(this.GetGameInstance()).StopInDevice(player);
    }
  }

  public func ConfirmSeat() -> Bool {
    if !IsDefined(this.seatedPlayer) || !this.seatOwnedWorkspot || this.exitRequested {
      return false;
    }
    if this.sitConfirmed {
      return true;
    }
    let spots = GameInstance.GetWorkspotSystem(this.GetGameInstance());
    if !spots.IsActorInWorkspot(this.seatedPlayer) {
      this.seatStableAt = 0.0;
      return false;
    }
    let info = spots.GetExtendedInfo(this.seatedPlayer);
    let delta = this.seatedPlayer.GetWorldPosition() - this.seatRoot;
    if this.SeatTime() - this.seatPhaseAt < 0.35
      || !IsDefined(info) || !info.isActive || info.entering || info.exiting || info.inMotion
      || delta.X * delta.X + delta.Y * delta.Y > 0.30 * 0.30 || AbsF(delta.Z) > 0.30
      || this.SeatHeading(this.seatedPlayer) < 0.85 {
      this.seatStableAt = 0.0;
      return false;
    }
    let now = this.SeatTime();
    if this.seatStableAt == 0.0 {
      this.seatStableAt = now;
      return false;
    }
    if now - this.seatStableAt < 0.20 {
      return false;
    }
    this.sitConfirmed = true;
    if IsDefined(this.bathroomShot) {
      this.bathroomShot.RefreshBody(true);
    }
    this.TraceSeat("seated and stable");
    this.RefreshPrompt();
    return true;
  }

  public func CheckSeatPosition() {
    if !IsDefined(this.seatedPlayer) {
      return;
    }
    if this.seatedPlayer.IsDead() || this.seatedPlayer.IsInCombat() {
      this.ClearSeat(true);
      return;
    }
    let now = this.SeatTime();
    if this.shotForToilet && !this.seatExitSent {
      this.TickBathroomShot();
    }
    let age = now - this.seatPhaseAt;
    if !this.seatStarted {
      if age >= 5.0 {
        this.TraceSeat("standing approach or outward turn did not complete");
        this.ClearSeat();
      }
      return;
    }
    let game = this.GetGameInstance();
    let spots = GameInstance.GetWorkspotSystem(game);
    let active = spots.IsActorInWorkspot(this.seatedPlayer);
    let position = this.seatedPlayer.GetWorldPosition();
    if !(position.Z >= this.seatFloor - 0.30 && Vector4.Distance(position, this.seatReturnPosition) <= 4.0) {
      this.TraceSeat("actor left bathroom bounds");
      this.ClearSeat();
      return;
    }
    let view: Transform;
    let camera = GameInstance.GetCameraSystem(game);
    let hasView = IsDefined(camera) && camera.GetActiveCameraWorldTransform(view);
    let cameraPosition = Transform.GetPosition(view);
    if this.seatOwnedWorkspot && hasView && IsDefined(this.bathroomShot) && this.bathroomShot.Failed()
      && Vector4.Distance(position, cameraPosition) > 10.0 {
      this.TraceSeat("ending the workspot because its gameplay view is outside the bathroom");
      this.ClearSeat(true);
      return;
    }
    if this.seatTraceSamples > 0 && now >= this.seatTraceNext {
      this.seatTraceSamples -= 1;
      this.seatTraceNext = now + 0.30;
      this.TraceSeat(s"workspot active \(active); camera present \(hasView) (\(cameraPosition.X), \(cameraPosition.Y), \(cameraPosition.Z))");
    }
    if this.exitRequested || this.sitConfirmed {
      if this.exitRequested && !this.seatExitSent && this.BathroomCovered() {
        this.seatExitSent = true;
        spots.StopInDevice(this.seatedPlayer);
      }
      if !active || (this.exitRequested && age >= 2.0) {
        let ended = this.sitConfirmed && this.seatExitSent && !active;
        this.seatCompleted = ended;
        if ended {
          if !this.seatExitClothingReady {
            return;
          }
          if !this.seatExitPlaced {
            this.seatExitPlaced = true;
            GameInstance.GetTeleportationFacility(game).Teleport(this.seatedPlayer, this.seatApproach,
              Quaternion.ToEulerAngles(this.seatFacing));
            this.SetBathroomShot(null, false);
            this.TickBathroomShot(true);
            if this.DepartSeat(this.seatApproach, now) {
              return;
            }
          } else {
            if this.seatDepartureIssued {
              this.RevealBathroomAfterCut();
            }
            if this.DepartSeat(position, now) {
              return;
            }
          }
        }
        this.TraceSeat(this.seatCompleted ? "stand-up ended" : "seated workspot interrupted");
        this.ClearSeat();
      }
      return;
    }
    let timeout = this.seatOwnedWorkspot ? 3.20 : 1.20;
    if age < timeout {
      return;
    }
    this.TraceSeat("seat could not be confirmed");
    this.ClearSeat();
  }

  private func DepartSeat(position: Vector4, now: Float) -> Bool {
    if this.seatDepartureUntil > 0.0 {
      return now < this.seatDepartureUntil && Vector4.Distance(position, this.seatDepartureTarget) > 0.12;
    }
    if !this.IsAtSeatApproach(position) || this.SeatHeading(this.seatedPlayer) < 0.90 {
      this.TraceSeat("stand-up ended away from the authored standing endpoint");
      return false;
    }
    let forward = Quaternion.GetForward(this.seatFacing);
    for distance in [0.90, 0.45] {
      let goal = this.seatApproach + forward * distance;
      goal.W = 1.0;
      let floor: Vector4;
      if this.FindStandingFloor(goal, 0.40, floor) && AbsF(floor.Z - this.seatFloor) <= 0.13
        && this.SeatPathClear(position, floor, Quaternion.GetRight(this.seatFacing)) {
        this.seatDepartureTarget = floor;
        this.seatDepartureUntil = now + Vector4.Distance(position, floor) / 1.15 + 0.20;
        this.TraceSeat("leaving the toilet on foot");
        return true;
      }
    }
    return false;
  }

  private func ReturnToSeatStandingPoint() {
    if !this.seatCompleted {
      GameInstance.GetTeleportationFacility(this.GetGameInstance()).Teleport(this.seatedPlayer, this.seatReturnPosition, this.seatReturnRotation);
    }
  }

  public func CompletedSeat() -> Bool = this.seatCompleted;

  private func RequestStand() {
    if this.exitRequested {
      return;
    }
    if !this.sitConfirmed {
      this.TraceSeat("entry cancelled");
      this.ClearSeat();
      return;
    }
    this.exitRequested = true;
    this.seatEntryStopping = false;
    this.seatPhaseAt = this.SeatTime();
    this.RefreshPrompt();
    this.TraceSeat("stand-up requested");
    this.CoverBathroom();
  }

  public func ClearSeat(opt leavePlayerInPlace: Bool) {
    if this.shotForToilet {
      this.SetBathroomShot(null, false);
      this.TickBathroomShot(true);
    }
    if this.seatCompleted {
      this.RevealBathroomAfterCut();
    } else {
      this.RevealBathroom();
    }
    if IsDefined(this.seatedPlayer) {
      let game = this.GetGameInstance();
      let spots = GameInstance.GetWorkspotSystem(game);
      if this.seatOwnedWorkspot && spots.IsActorInWorkspot(this.seatedPlayer) {
        spots.SendFastExitSignal(this.seatedPlayer);
      }
      if !leavePlayerInPlace && this.seatAlignmentReady && !this.seatedPlayer.IsDead()
        && (!spots.IsActorInWorkspot(this.seatedPlayer) || this.seatOwnedWorkspot) {
        this.ReturnToSeatStandingPoint();
      }
      this.seatedPlayer.UnregisterInputListener(this);
      if this.seatedPlayer == this.promptPlayer {
        this.promptPlayer.RegisterInputListener(this, n"ChoiceApply");
        this.promptPlayer.RegisterInputListener(this, n"ChoiceScrollDown");
        this.promptPlayer.RegisterInputListener(this, n"ChoiceScrollUp");
        this.promptPlayer.RegisterInputListener(this, n"back");
      }
    }
    this.seatStarted = false;
    this.seatOwnedWorkspot = false;
    this.seatAlignmentReady = false;
    this.seatGroup = n"";
    this.seatedPlayer = null;
    this.sitConfirmed = false;
    this.exitRequested = false;
    this.RefreshPrompt();
  }

  public func EnsureNearby(player: ref<PlayerPuppet>, opt debugPrompts: Bool) {
    let game = this.GetGameInstance();
    let entities = GameInstance.GetDynamicEntitySystem();
    let locations = LocationSystem.Get(game);
    if !IsDefined(locations) || !IsDefined(entities) || !entities.IsReady() || !IsDefined(player) {
      return;
    }
    let sampled = locations.HasApartmentPresenceSample();
    let apartment = locations.GetCurrentApartment();
    if sampled && (!this.washroomPresenceReady || NotEquals(apartment, this.washroomApartment)) {
      Info("Locations", IsNameValid(apartment) ? s"washroom active apartment=\(apartment)" : "washroom standby");
    }
    this.washroomPresenceReady = sampled;
    this.washroomApartment = apartment;
    if !this.toiletsEnabled && this.HasActiveApartmentWork() {
      this.toiletsEnabled = this.CheckSeatAssets();
    }
    this.ActivateProvider();
    if this.refreshFixtures && !this.BlocksLocationPrompts() { this.ClearMarkers(); }
    this.PreparePromptHost(player);
    let position = player.GetWorldPosition();
    if this.toiletsEnabled && this.HasActiveApartmentWork() {
      for fixture in this.fixtures {
        if Equals(fixture.owner, n"TXEX") && this.AllowsFixtureWork(fixture)
          && fixture.kind == 3 && Vector4.Distance(position, fixture.position) < 15.0 {
          this.EnsureSeatMarker(entities, fixture);
        }
      }
      this.TryStartSeat();
      this.SuspendNativeFlushPrompts();
    } else {
      this.RestoreNativeFlushPrompts();
    }
    this.TickPromptHost(player, debugPrompts);
  }

  protected func LoadBuiltInFixtures(locations: ref<LocationSystem>) {
    for apartment in [n"H10", n"Northside", n"Japantown", n"Glen", n"CorpoPlaza"] {
      for fixture in locations.ListLocations(n"TXEX", apartment) { ArrayPush(this.fixtures, fixture); }
    }
  }

  protected func BlocksLocationPrompts() -> Bool = this.HasPendingSeat() || this.ShowerActive();

  protected func OffersDeviceRows(fixture: ref<LocationInfo>) -> Bool =
    Equals(fixture.owner, n"TXEX") && (fixture.kind == 4 && this.redressAvailable || fixture.kind == 3 && this.CanOfferSeat());

  protected func IsDeviceFixture(fixture: ref<LocationInfo>) -> Bool =
    Equals(fixture.owner, n"TXEX") && (fixture.kind == 4 || fixture.kind == 3 && this.toiletsEnabled);

  protected func DeviceMarkerPosition(fixture: ref<LocationInfo>) -> Vector4 {
    let anchor = fixture.position;
    if fixture.kind == 3 {
      anchor += Quaternion.GetForward(fixture.orientation) * 0.60;
      anchor.Z = fixture.position.Z + 0.68;
      anchor.W = 1.0;
    }
    return anchor;
  }

  protected func DeviceMarkerIcon(fixture: ref<LocationInfo>) -> TweakDBID =
    fixture.kind == 3 ? t"TransmogEX.UIIcon.Toilet" : t"TransmogEX.UIIcon.TowelRack";

  protected func AddExitChoice(out hub: ListChoiceHubData) {
    let stand: ListChoiceData;
    let showerExit = this.ShowShowerExit();
    stand.localizedName = showerExit ? "Leave Shower" : "Get up";
    ChoiceTypeWrapper.SetType(stand.type, gameinteractionsChoiceType.QuestImportant);
    let icon = TweakDBInterface.GetChoiceCaptionIconPartRecord(showerExit ? t"ChoiceCaptionParts.ShowerIcon" : ApartmentDevices.ToiletIcon());
    if IsDefined(icon) {
      InteractionChoiceCaption.AddPartFromRecord(stand.captionParts, icon);
    }
    hub.title = showerExit ? "Shower" : "Toilet";
    hub.activityState = EVisualizerActivityState.Active;
    hub.choices = [stand];
  }

  protected func AppendDeviceRows(fixture: ref<LocationInfo>) {
  if Equals(fixture.owner, n"TXEX") && fixture.kind == 3 && this.CanOfferSeat() {
    this.hub.title = "Toilet";
    this.AddPromptRow("Use toilet", ApartmentDevices.ToiletIcon());
    let target = this.FindFlushTarget(fixture.group);
    if IsDefined(target) {
      this.AddPromptRow("Flush", t"ChoiceCaptionParts.UseIcon", target.used);
    }
  } else if Equals(fixture.owner, n"TXEX") && fixture.kind == 4 {
    this.hub.title = "Towel Rack";
    if this.redressAvailable {
      this.AddPromptRow("Wear clothes", ApartmentWardrobeChoices.OutfitIcon());
    }
  }
  }

  protected func HandleSceneInput(name: CName, type: gameinputActionType) -> Bool {
    let shower = StandaloneShower.Get();
    if IsDefined(shower) && shower.Active() {
      if Equals(name, n"back") && Equals(type, gameinputActionType.BUTTON_RELEASED) {
        shower.Stop(this.GetGameInstance(), false, true);
        return true;
      }
      if shower.CanLeave() && this.OwnsPromptSelection() && Equals(name, n"ChoiceApply")
        && Equals(type, gameinputActionType.BUTTON_PRESSED) {
        shower.RequestLeave(this.GetGameInstance());
        return true;
      }
      return false;
    }
    if IsDefined(this.seatedPlayer) && (Equals(name, n"TXEX_LeaveToilet") || Equals(name, n"back"))
      && Equals(type, gameinputActionType.BUTTON_RELEASED) {
      this.RequestStand();
      return true;
    }
    if this.ShowStandChoice() && this.OwnsPromptSelection() && Equals(name, n"ChoiceApply")
      && Equals(type, gameinputActionType.BUTTON_PRESSED) {
      this.RequestStand();
      return true;
    }
    return false;
  }

  protected func ActivateDeviceRow(fixture: ref<LocationInfo>) {
    if fixture.kind == 3 {
      let target = this.FindFlushTarget(fixture.group);
      if IsDefined(target) && this.cursor == 1 {
        let state = target.toilet.GetDevicePS();
        if IsDefined(state) && state.TXEX_QueueFlush(this.promptPlayer) {
          this.MarkDeviceAction(fixture);
          target.used = true;
          this.BuildPrompt();
          this.RefreshPrompt();
        }
      } else {
        this.StartToilet(this.promptPlayer, fixture.group);
      }
    } else {
      this.redressRequested = this.redressAvailable;
      if this.redressRequested {
        this.MarkDeviceAction(fixture);
      }
    }
  }

  public func Reset() {
    this.washroomPresenceReady = false;
    this.washroomApartment = n"";
    if IsDefined(this.bathroomShot) {
      this.bathroomShot.Close(true);
      this.bathroomShot = null;
    }
    this.shotPlayer = null;
    this.ClearSeat(true);
    if IsDefined(this.bathroomFade) {
      this.bathroomFade.Close();
    }
    this.ResetPromptHost();
    this.redressAvailable = false;
    this.redressRequested = false;
    this.activatedDevice = null;
    this.activatedDeviceUntil = 0.0;
    this.ClearMarkers();
    this.RestoreNativeFlushPrompts();
    this.toiletsEnabled = false;
  }

}

@wrapMethod(PlayerPuppet)
protected cb func OnWorkspotStartedEvent(event: ref<WorkspotStartedEvent>) -> Bool {
  let result = wrappedMethod(event);
  let devices = ApartmentDevices.Get(this.GetGame());
  if IsDefined(devices) {
    devices.OnSeatWorkspotStarted(this, event);
  }
  let shower = StandaloneShower.Get();
  if IsDefined(shower) {
    shower.AcknowledgePose(this, event);
  }
  return result;
}

@wrapMethod(StandEvents)
protected final func OnTick(timeDelta: Float, stateContext: ref<StateContext>, scriptInterface: ref<StateGameScriptInterface>) -> Void {
  wrappedMethod(timeDelta, stateContext, scriptInterface);
  let devices = ApartmentDevices.Get(scriptInterface.GetGame());
  if IsDefined(devices) {
    devices.ApplySeatAlignment(scriptInterface.executionOwner, stateContext);
  }
}

@wrapMethod(ToiletControllerPS)
public func GetActions(out actions: array<ref<DeviceAction>>, context: GetActionsContext) -> Bool {
  let result = wrappedMethod(actions, context);
  let game = this.GetGameInstance();
  let toilet = GameInstance.FindEntityByID(game, PersistentID.ExtractEntityID(this.GetID())) as Toilet;
  let devices = ApartmentDevices.Get(game);
  if IsDefined(toilet) && IsDefined(devices) {
    devices.TrackToilet(toilet);
    if devices.OwnsFlushPrompt(toilet) {
      let i = ArraySize(actions) - 1;
      while i >= 0 {
        if IsDefined(actions[i] as Flush) {
          ArrayErase(actions, i);
        }
        i -= 1;
      }
    }
  }
  return result;
}

@addMethod(ToiletControllerPS)
public func TXEX_IsFlushing() -> Bool = this.m_isFlushing;

@addMethod(ToiletControllerPS)
public func TXEX_QueueFlush(player: ref<PlayerPuppet>) -> Bool {
  if this.m_isFlushing || !IsDefined(player) {
    return false;
  }
  let action = this.ActionFlush();
  action.SetExecutor(player);
  GameInstance.GetPersistencySystem(this.GetGameInstance()).QueuePSEvent(this.GetID(), this.GetClassName(), action);
  Info("Toilet", "vanilla flush action queued");
  return true;
}

