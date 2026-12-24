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
  private let reclaimed: Bool;
  private let startOffset: Vector4;
  private let orbit: Float;
  private let lift: Float;
  private let zoom: Float;
  private let hint: ref<inkText>;
  private let hintLayer: wref<inkCompoundWidget>;

  public func Update(player: ref<PlayerPuppet>, enabled: Bool, toilet: Bool, opt seatRoot: Vector4, opt seatFacing: Quaternion) {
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
    let target = (toilet ? seatRoot : player.GetWorldPosition()) + new Vector4(0.0, 0.0, toilet ? 1.08 : 1.30, 0.0);
    let now = this.Now();
    let active: Transform;
    if !GameInstance.GetCameraSystem(this.game).GetActiveCameraWorldTransform(active) {
      this.Decline("no active camera transform");
      return;
    }
    let activePosition = Transform.GetPosition(active);
    let entities = GameInstance.GetDynamicEntitySystem();
    if !EntityID.IsDefined(this.entityID) {
      let forward = toilet ? Quaternion.GetForward(seatFacing) : GameInstance.GetCameraSystem(this.game).GetActiveCameraForward();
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
        if toilet && !this.reclaimed && Vector4.Distance(target, activePosition) > 10.0 {
          this.reclaimed = true;
          this.camera.Activate(0.0, false);
          this.visibleAfter = now + 0.15;
          Info("BathroomCamera", "reclaimed the view after an out-of-bounds workspot camera");
        } else {
          this.Decline("another camera became active");
        }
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
    this.startOffset = position - target;
    this.reclaimed = false;
    this.orbit = 0.0;
    this.lift = 0.0;
    this.zoom = 1.0;
    this.ApplyShot(position, target);
    this.camera.Activate(0.35, false);
    this.running = true;
    this.visibleAfter = now + 0.50;
    for action in [n"TXEX_OrbitLeft", n"TXEX_OrbitRight", n"TXEX_CameraUp", n"TXEX_CameraDown",
      n"TXEX_ZoomIn", n"TXEX_ZoomOut", n"TXEX_ResetCamera"] {
      player.RegisterInputListener(this, action);
    }
    this.ShowHints();
    Info("BathroomCamera", "interaction camera activated");
  }

  private func ApplyShot(position: Vector4, target: Vector4) {
    this.lastPosition = position;
    let localPosition = position - this.origin;
    localPosition.W = 1.0;
    this.camera.SetLocalPosition(localPosition);
    this.camera.SetLocalOrientation(Quaternion.BuildFromDirectionVector(Vector4.Normalize(target - position), Vector4.UP()));
    this.camera.SetFOV(61.0);
  }

  protected cb func OnAction(action: ListenerAction, consumer: ListenerActionConsumer) -> Bool {
    if !this.running || !IsDefined(this.owner) || !IsDefined(this.camera) ||
      NotEquals(ListenerAction.GetType(action), gameinputActionType.BUTTON_PRESSED) {
      return false;
    }
    let orbit = this.orbit;
    let lift = this.lift;
    let zoom = this.zoom;
    switch ListenerAction.GetName(action) {
      case n"TXEX_OrbitLeft": orbit += 0.15; break;
      case n"TXEX_OrbitRight": orbit -= 0.15; break;
      case n"TXEX_CameraUp": lift = MinF(lift + 0.10, 0.55); break;
      case n"TXEX_CameraDown": lift = MaxF(lift - 0.10, -0.30); break;
      case n"TXEX_ZoomIn": zoom = MaxF(zoom - 0.09, 0.60); break;
      case n"TXEX_ZoomOut": zoom = MinF(zoom + 0.09, 1.80); break;
      case n"TXEX_ResetCamera": orbit = 0.0; lift = 0.0; zoom = 1.0; break;
      default: return false;
    }
    let target = this.origin;
    let offset = this.startOffset;
    let direction = new Vector4(offset.X * CosF(orbit) - offset.Y * SinF(orbit),
      offset.X * SinF(orbit) + offset.Y * CosF(orbit), offset.Z, 0.0);
    let position = target + direction * zoom + new Vector4(0.0, 0.0, lift, 0.0);
    let side = Vector4.Normalize(new Vector4(direction.Y, -direction.X, 0.0, 0.0));
    if this.HasClearView(target, side, position) {
      this.orbit = orbit;
      this.lift = lift;
      this.zoom = zoom;
      this.ApplyShot(position, target);
      this.visibleAfter = this.Now() + 0.12;
    }
    ListenerActionConsumer.Consume(consumer);
    return true;
  }

  private func ShowHints() {
    let layer = GameInstance.GetInkSystem().GetLayer(n"inkHUDLayer");
    if !IsDefined(layer) {
      return;
    }
    this.hintLayer = layer.GetVirtualWindow();
    if !IsDefined(this.hintLayer) {
      return;
    }
    this.hint = new inkText();
    this.hint.SetFontFamily("base\\gameplay\\gui\\fonts\\raj\\raj.inkfontfamily");
    this.hint.SetFontSize(25);
    this.hint.SetTintColor(new HDRColor(0.35, 0.9, 1.0, 1.0));
    this.hint.SetAnchor(inkEAnchor.BottomLeft);
    this.hint.SetAnchorPoint(new Vector2(0.0, 1.0));
    this.hint.SetMargin(new inkMargin(55.0, 0.0, 0.0, 80.0));
    this.hint.SetText("INTERACTION CAMERA\nLeft / Right  Orbit    Up / Down  Height\nPage Up / Down  Zoom    Home  Reset");
    this.hint.Reparent(this.hintLayer);
  }

  private func Now() -> Float = EngineTime.ToFloat(GameInstance.GetSimTime(this.game));

  public func HasEntity() -> Bool = EntityID.IsDefined(this.entityID);

  public func Ready() -> Bool = this.declined || this.running && this.Now() >= this.visibleAfter;

  public func Failed() -> Bool = this.declined;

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
    if this.running && IsDefined(this.owner) {
      this.owner.UnregisterInputListener(this);
    }
    if IsDefined(this.hint) && IsDefined(this.hintLayer) {
      this.hintLayer.RemoveChild(this.hint);
      this.hint = null;
    }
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
