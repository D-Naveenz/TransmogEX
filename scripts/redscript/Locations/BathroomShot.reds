module TransmogEX.Locations

import TransmogEX.Diagnostics.Info

private class BathroomShot {
  private let entityID: EntityID;
  private let camera: wref<CameraComponent>;
  private let owner: wref<PlayerPuppet>;
  private let game: GameInstance;
  private let origin: Vector4;
  private let lastPosition: Vector4;
  private let visibleAfter: Float;
  private let deleteAt: Float;
  private let requestedAt: Float;
  private let viewHeading: Vector4;
  private let representation: wref<TakeOverControlSystem>;
  private let running: Bool;
  private let declined: Bool;

  public func Update(player: ref<PlayerPuppet>, enabled: Bool, toilet: Bool) {
    if !enabled || !IsDefined(player) || player.IsDead() || player.IsInCombat() {
      this.Close(false);
      this.declined = false;
      return;
    }
    if this.deleteAt > 0.0 {
      this.Close(false);
      return;
    }
    if this.declined {
      return;
    }
    if IsDefined(this.owner) && this.owner != player {
      this.Close(true);
    }
    this.game = player.GetGame();
    let target = player.GetWorldPosition() + new Vector4(0.0, 0.0, toilet ? 1.08 : 1.30, 0.0);
    let now = this.Now();
    let active: Transform;
    if !GameInstance.GetCameraSystem(this.game).GetActiveCameraWorldTransform(active) {
      this.Decline("no active camera transform");
      return;
    }
    let activePosition = Transform.GetPosition(active);
    let entities = GameInstance.GetDynamicEntitySystem();
    if !EntityID.IsDefined(this.entityID) {
      let forward = GameInstance.GetCameraSystem(this.game).GetActiveCameraForward();
      forward.Z = 0.0;
      forward.W = 0.0;
      this.viewHeading = Vector4.Length(forward) > 0.05 ? Vector4.Normalize(forward) : player.GetWorldForward();
      let spec = new DynamicEntitySpec();
      spec.templatePath = r"transmogex\\bathroom\\camera.ent";
      spec.position = target;
      spec.orientation = new Quaternion(0.0, 0.0, 0.0, 1.0);
      spec.alwaysSpawned = true;
      spec.active = true;
      this.entityID = entities.CreateEntity(spec);
      this.owner = player;
      this.requestedAt = now;
      if !EntityID.IsDefined(this.entityID) {
        this.Decline("camera entity could not be spawned");
      }
      return;
    }
    if !IsDefined(this.camera) {
      let entity = entities.GetEntity(this.entityID) as GameObject;
      if IsDefined(entity) {
        this.camera = entity.FindComponentByName(n"TXEX_BathroomShot") as CameraComponent;
        this.origin = entity.GetWorldPosition();
      }
      if !IsDefined(this.camera) {
        if now - this.requestedAt > 0.85 {
          this.Decline("camera entity did not attach");
        }
        return;
      }
    }
    if this.running {
      if now >= this.visibleAfter && Vector4.Distance(this.lastPosition, activePosition) > 0.38 {
        this.Decline("another camera became active");
      }
      return;
    }
    let position: Vector4;
    let back = this.viewHeading * -1.0;
    let right = new Vector4(this.viewHeading.Y, -this.viewHeading.X, 0.0, 0.0);
    if !this.FindShot(target, back, right, position) {
      this.Decline("no clear camera position");
      return;
    }
    let thirdPerson = player.FindComponentByName(n"tppCamera") as CameraComponent;
    if !IsDefined(thirdPerson) || Vector4.Distance(Matrix.GetTranslation(thirdPerson.GetLocalToWorld()), activePosition) > 0.38 {
      this.representation = GameInstance.GetScriptableSystemsContainer(this.game).Get(n"TakeOverControlSystem") as TakeOverControlSystem;
      if !IsDefined(this.representation) {
        this.Decline("third-person representation is unavailable");
        return;
      }
      this.representation.EnablePlayerTPPRepresenation(true);
    }
    this.lastPosition = position;
    let localPosition = position - this.origin;
    localPosition.W = 1.0;
    this.camera.SetLocalPosition(localPosition);
    this.camera.SetLocalOrientation(Quaternion.BuildFromDirectionVector(Vector4.Normalize(target - position), Vector4.UP()));
    this.camera.SetFOV(61.0);
    this.camera.Activate(0.35, false);
    this.running = true;
    this.visibleAfter = now + 0.50;
    Info("BathroomCamera", "standalone bathroom view activated");
  }

  private func Now() -> Float = EngineTime.ToFloat(GameInstance.GetSimTime(this.game));

  public func HasEntity() -> Bool = EntityID.IsDefined(this.entityID);

  private func Position(target: Vector4, forward: Vector4, right: Vector4, distance: Float, side: Float) -> Vector4 =
    target + forward * distance + right * side + new Vector4(0.0, 0.0, distance * 0.27, 0.0);

  private func FindShot(target: Vector4, forward: Vector4, right: Vector4, out position: Vector4) -> Bool {
    for distance in [1.25, 0.90, 0.65] {
      for side in [0.0, 0.42, -0.42] {
        position = this.Position(target, forward, right, distance, side);
        if this.HasClearView(target, right, position) {
          return true;
        }
        position = this.Position(target, forward * -1.0, right, distance, side);
        if this.HasClearView(target, right, position) {
          return true;
        }
      }
    }
    return false;
  }

  private func HasClearView(target: Vector4, right: Vector4, position: Vector4) -> Bool {
    let spatial = GameInstance.GetSpatialQueriesSystem(this.game);
    let hit: TraceResult;
    let shoulder = right * 0.12;
    let clearance = Vector4.Normalize(position - target) * 0.12;
    return !spatial.SyncRaycastByCollisionGroup(target, position + clearance, n"Static", hit, true, false)
      && !spatial.SyncRaycastByCollisionGroup(target + shoulder, position + shoulder + clearance, n"Static", hit, true, false)
      && !spatial.SyncRaycastByCollisionGroup(target - shoulder, position - shoulder + clearance, n"Static", hit, true, false);
  }

  private func Decline(reason: String) {
    this.declined = true;
    this.Close(false);
    Info("BathroomCamera", reason);
  }

  public func Close(immediate: Bool) {
    if this.running && IsDefined(this.camera) {
      this.camera.Deactivate(immediate ? 0.0 : 0.25, false);
      this.deleteAt = immediate ? 0.0 : this.Now() + 0.35;
      Info("BathroomCamera", "standalone bathroom view released");
    }
    this.running = false;
    if EntityID.IsDefined(this.entityID) && (immediate || this.deleteAt == 0.0 || this.Now() >= this.deleteAt) {
      if IsDefined(this.representation) {
        let active: Transform;
        let thirdPerson: ref<CameraComponent>;
        if IsDefined(this.owner) {
          thirdPerson = this.owner.FindComponentByName(n"tppCamera") as CameraComponent;
        }
        if !IsDefined(thirdPerson) || !GameInstance.GetCameraSystem(this.game).GetActiveCameraWorldTransform(active)
          || Vector4.Distance(Matrix.GetTranslation(thirdPerson.GetLocalToWorld()), Transform.GetPosition(active)) > 0.38 {
          this.representation.EnablePlayerTPPRepresenation(false);
        }
        this.representation = null;
      }
      GameInstance.GetDynamicEntitySystem().DeleteEntity(this.entityID);
      this.entityID = new EntityID();
      this.deleteAt = 0.0;
      this.owner = null;
      this.camera = null;
    }
  }
}
