module TransmogEX.Locations

import TransmogEX.Diagnostics.Info

private enum ShowerPhase { Idle = 0, Covering = 1, StartingPose = 2, Holding = 3, Leaving = 4 }

// Owns one free-roam shower from the accepted scene choice through teardown.
// CET bridges the existing TransmogEX clothing API while the entry fade is
// opaque. The stock scene supplies the caption and never starts its workspot.
public class StandaloneShower extends ScriptableService {
  private let phase: ShowerPhase;
  private let apartment: CName;
  private let player: wref<PlayerPuppet>;
  private let waterDevice: wref<GameObject>;
  private let waterEffect: CName;
  private let waterStarted: Bool;
  private let marker: EntityID;
  private let entryPosition: Vector4;
  private let entryOrientation: EulerAngles;
  private let poseRoot: Vector4;
  private let poseFacing: Quaternion;
  private let clothesReady: Bool;
  private let poseStarted: Bool;
  private let poseAcknowledged: Bool;
  private let completed: Bool;
  private let deadline: Float;

  public static func Get() -> ref<StandaloneShower> =
    GameInstance.GetScriptableServiceContainer().GetService(n"TransmogEX.Locations.StandaloneShower") as StandaloneShower;

  public static func Fact(apartment: CName) -> String = "txex_shower_request_" + NameToString(apartment);

  private static func MarkerPath() -> ResRef = r"transmogex\\bathroom\\shower.ent";

  public static func HasAssets() -> Bool {
    let depot = GameInstance.GetResourceDepot();
    return depot.ResourceExists(StandaloneShower.MarkerPath())
      && depot.ResourceExists(r"transmogex\\bathroom\\shower.workspot")
      && depot.ResourceExists(r"transmogex\\bathroom\\camera.ent")
      && depot.ResourceExists(r"base\\animations\\quest\\main_quests\\epilogue\\q203\\q203_01_wakeup\\body\\q203_01_wakeup__player_male.anims")
      && depot.ResourceExists(r"base\\animations\\quest\\main_quests\\epilogue\\q203\\q203_01_wakeup\\body\\q203_01_wakeup__player_female.anims");
  }

  private cb func OnLoad() {
    let callbacks = GameInstance.GetCallbackSystem();
    callbacks.RegisterCallback(n"Session/Ready", this, n"OnReady");
    callbacks.RegisterCallback(n"Session/BeforeEnd", this, n"OnEnd");
  }

  private cb func OnReady(event: ref<GameSessionEvent>) {
    if !event.IsPreGame() { this.ClearRequests(GetGameInstance()); }
  }

  private cb func OnEnd(event: ref<GameSessionEvent>) {
    if !event.IsPreGame() {
      this.Stop(GetGameInstance(), false, false);
      this.ClearRequests(GetGameInstance());
    }
  }

  private func ClearRequests(game: GameInstance) {
    let quests = GameInstance.GetQuestsSystem(game);
    for apartment in [n"H10", n"Northside", n"Japantown", n"Glen", n"CorpoPlaza"] {
      let fact = StandaloneShower.Fact(apartment);
      if quests.GetFactStr(fact) != 0 { quests.SetFactStr(fact, 0); }
    }
  }

  public func Active() -> Bool = NotEquals(this.phase, ShowerPhase.Idle);
  public func CanLeave() -> Bool = Equals(this.phase, ShowerPhase.Holding);
  public func Completed() -> Bool = this.completed;
  public func Apartment() -> CName = this.apartment;

  // Use the authored pose transform throughout the camera handoff. The
  // player's transform can change while the workspot acquires the actor.
  public func CameraRoot() -> Vector4 = this.poseRoot;
  public func CameraFacing() -> Quaternion = this.poseFacing;
  public func PoseRequested() -> Bool = this.poseStarted;

  public func RequestLeave(game: GameInstance) {
    if !this.CanLeave() { return; }
    this.phase = ShowerPhase.Leaving;
    let devices = ApartmentDevices.Get(game);
    devices.CoverBathroom();
    devices.RefreshShowerPrompt();
  }

  // CET omits implicit GameInstance arguments. Expose a parameterless query
  // tied to the player captured when this shower accepted its request.
  public func NeedsClothing() -> Bool =
    Equals(this.phase, ShowerPhase.Covering) && !this.clothesReady && IsDefined(this.player)
    && ApartmentDevices.Get(this.player.GetGame()).BathroomCovered();

  public func ConfirmClothing() { this.clothesReady = true; }

  public func Tick(player: ref<PlayerPuppet>) {
    let game = player.GetGame();
    let devices = ApartmentDevices.Get(game);
    let locations = LocationSystem.Get(game);
    let current = locations.GetCurrentApartment();
    let now = EngineTime.ToFloat(GameInstance.GetSimTime(game));
    if !this.Active() {
      if IsNameValid(current) && NotEquals(current, n"None") && !devices.HasPendingSeat()
        && GameInstance.GetQuestsSystem(game).GetFactStr(StandaloneShower.Fact(current)) == 1 {
        this.Begin(player, current, now);
      }
      return;
    }
    if this.player != player || player.IsDead() || player.IsInCombat() || NotEquals(current, this.apartment) {
      this.Stop(game, false, false);
      return;
    }
    let spots = GameInstance.GetWorkspotSystem(game);
    if Equals(this.phase, ShowerPhase.Leaving) {
      if devices.BathroomCovered() { this.Stop(game, true, true); }
      return;
    }
    if Equals(this.phase, ShowerPhase.Holding) {
      if !spots.IsActorInWorkspot(player) || !IsDefined(this.waterDevice) || devices.BathroomViewFailed() {
        this.Stop(game, false, true);
      }
      return;
    }
    if now > this.deadline || devices.BathroomViewFailed() {
      Info("Shower", NameToString(this.apartment) + (devices.BathroomViewFailed() ? " camera declined"
        : s" entry timed out; phase=\(EnumInt(this.phase)) clothing=\(this.clothesReady) poseAck=\(this.poseAcknowledged)"));
      this.Stop(game, false, true);
      return;
    }
    if Equals(this.phase, ShowerPhase.Covering) {
      let marker = GameInstance.GetDynamicEntitySystem().GetEntity(this.marker) as GameObject;
      if !this.clothesReady || !devices.BathroomCovered() || !IsDefined(marker) { return; }
      // Establish the world camera while the actor still has the gameplay
      // camera. Keep the fade opaque through the subsequent workspot handoff.
      devices.SetBathroomShot(player, false);
      devices.TickBathroomShot();
      if !devices.BathroomViewReady() || devices.BathroomViewFailed() { return; }
      if spots.IsActorInWorkspot(player) || !IsDefined(marker.FindComponentByName(n"TXEX_Shower")) {
        Info("Shower", NameToString(this.apartment) + " pose unavailable at camera handoff");
        this.Stop(game, false, true);
        return;
      }
      this.phase = ShowerPhase.StartingPose;
      this.poseStarted = true;
      Info("Shower", NameToString(this.apartment) + " camera ready; requesting standalone pose");
      spots.PlayInDeviceSimple(marker, player, true, n"TXEX_Shower", n"TXEX_Shower", n"", 0.0,
        WorkspotSlidingBehaviour.PlayAtResourcePosition);
      return;
    }
    devices.TickBathroomShot();
    if this.poseAcknowledged && spots.IsActorInWorkspot(player) {
      let pose = spots.GetExtendedInfo(player);
      if !IsDefined(pose) || !pose.isActive || pose.entering || pose.exiting || pose.inMotion { return; }
      if devices.BathroomViewReady() && !devices.BathroomViewFailed() {
        this.phase = ShowerPhase.Holding;
        devices.TickBathroomShot();
        GameObjectEffectHelper.StartEffectEvent(this.waterDevice, this.waterEffect, true);
        GameObject.PlaySound(player, n"q001_sc_01_shower_start_loop");
        this.waterStarted = true;
        devices.RevealBathroom();
        devices.RefreshShowerPrompt();
        Info("Shower", NameToString(this.apartment) + " standalone pose and camera ready");
      }
    }
  }

  private func Begin(player: ref<PlayerPuppet>, apartment: CName, now: Float) {
    let game = player.GetGame();
    let devices = ApartmentDevices.Get(game);
    let locations = LocationSystem.Get(game);
    let fixture = locations.GetApartmentLocation(apartment, n"Shower");
    let water = GameInstance.FindEntityByID(game, locations.GetApartmentShowerDevice(apartment)) as GameObject;
    let standing = player.GetWorldPosition();
    let planar = IsDefined(fixture) ? fixture.animation.position : standing;
    // A streamed shower can use its wall mount or stall trim as its origin.
    // Probe below V's standing height at the authored horizontal pose point.
    planar.Z = standing.Z;
    let floor: Vector4;
    let quests = GameInstance.GetQuestsSystem(game);
    if !IsDefined(fixture) || !IsDefined(water) || player.IsDead() || player.IsInCombat()
      || GameInstance.GetWorkspotSystem(game).IsActorInWorkspot(player)
      || Vector4.Distance(standing, planar) > 3.3
      || !devices.FindStandingFloor(planar, 0.72, floor)
      || AbsF(floor.Z - standing.Z) > 0.72 {
      quests.SetFactStr(StandaloneShower.Fact(apartment), 0);
      Info("Shower", NameToString(apartment) + " refused entry without a nearby fixture and standing floor");
      return;
    }
    let spec = new DynamicEntitySpec();
    spec.templatePath = StandaloneShower.MarkerPath();
    spec.position = floor;
    spec.orientation = fixture.animation.orientation;
    spec.alwaysSpawned = true;
    spec.active = true;
    this.marker = GameInstance.GetDynamicEntitySystem().CreateEntity(spec);
    if !EntityID.IsDefined(this.marker) {
      quests.SetFactStr(StandaloneShower.Fact(apartment), 0);
      return;
    }
    this.phase = ShowerPhase.Covering;
    this.player = player;
    this.apartment = apartment;
    this.waterDevice = water;
    this.waterEffect = Equals(apartment, n"Glen") || Equals(apartment, n"CorpoPlaza") ? n"shower" : n"water";
    this.entryPosition = standing;
    this.entryOrientation = Quaternion.ToEulerAngles(player.GetWorldOrientation());
    this.poseRoot = floor;
    this.poseFacing = fixture.animation.orientation;
    this.clothesReady = false;
    this.completed = false;
    this.deadline = now + 4.0;
    quests.SetFactStr(StandaloneShower.Fact(apartment), 2);
    devices.CoverBathroom();
    devices.RefreshShowerPrompt();
    Info("Shower", NameToString(apartment) + " standalone entry accepted");
  }

  public func AcknowledgePose(player: ref<PlayerPuppet>, event: ref<WorkspotStartedEvent>) {
    if this.player == player && this.poseStarted && ArrayContains(event.tags, n"TXEX_BathroomShower") {
      this.poseAcknowledged = true;
    }
  }

  /// Completion is explicit. Interruption or session teardown never awards the
  /// effect or commits clothing retention. Mark idle before releasing resources
  /// so repeating a cleanup callback cannot award Refreshed a second time.
  public func Stop(game: GameInstance, complete: Bool, restorePosition: Bool) {
    if !this.Active() { return; }
    let player = this.player;
    this.completed = complete && Equals(this.phase, ShowerPhase.Leaving) && IsDefined(player) && !player.IsDead();
    this.phase = ShowerPhase.Idle;
    if IsDefined(this.waterDevice) && this.waterStarted {
      GameObjectEffectHelper.BreakEffectLoopEvent(this.waterDevice, this.waterEffect);
    }
    if IsDefined(player) && this.waterStarted { GameObject.PlaySound(player, n"q001_sc_01_shower_stop_loop"); }
    let devices = ApartmentDevices.Get(game);
    devices.SetBathroomShot(null, false);
    devices.TickBathroomShot(true);
    if IsDefined(player) && this.poseStarted {
      let spots = GameInstance.GetWorkspotSystem(game);
      if this.poseAcknowledged && spots.IsActorInWorkspot(player) {
        spots.StopInDevice(player);
      }
      if restorePosition && this.poseAcknowledged && !player.IsDead() {
        GameInstance.GetTeleportationFacility(game).Teleport(player, this.entryPosition, this.entryOrientation);
      }
    }
    if EntityID.IsDefined(this.marker) { GameInstance.GetDynamicEntitySystem().DeleteEntity(this.marker); }
    this.marker = new EntityID();
    if this.completed { StatusEffectHelper.ApplyStatusEffect(player, t"HousingStatusEffect.Refreshed"); }
    GameInstance.GetQuestsSystem(game).SetFactStr(StandaloneShower.Fact(this.apartment), 0);
    Info("Shower", NameToString(this.apartment) + (this.completed ? " completed" : " cancelled"));
    this.player = null;
    this.waterDevice = null;
    this.waterStarted = false;
    this.poseStarted = false;
    this.poseAcknowledged = false;
    if this.completed {
      devices.RevealBathroomAfterCut();
    } else {
      devices.RevealBathroom();
    }
    devices.RefreshShowerPrompt();
  }
}
