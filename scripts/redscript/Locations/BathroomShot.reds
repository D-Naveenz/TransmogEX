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
  private let previousHead: ItemID;
  private let cameraHead: ItemID;
  private let suppliedHead: Bool;
  private let running: Bool;
  private let viewConfirmed: Bool;
  private let declined: Bool;
  private let reclaimed: Bool;
  private let seatHandoffUntil: Float;
  private let startOffset: Vector4;
  private let orbit: Float;
  private let lift: Float;
  private let zoom: Float;
  private let hint: ref<inkText>;
  private let hintLayer: wref<inkCompoundWidget>;
  private let lastInputAt: Float;
  private let loggedInput: Bool;
  private let loggedObstruction: Bool;

  public func Update(player: ref<PlayerPuppet>, enabled: Bool, toilet: Bool, opt seatRoot: Vector4, opt seatFacing: Quaternion, opt seatStarted: Bool) {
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
      let forward = toilet ? Quaternion.GetForward(seatFacing) : player.GetWorldForward();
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
      if toilet && seatStarted && this.seatHandoffUntil == 0.0 {
        this.seatHandoffUntil = now + 1.0;
        this.visibleAfter = now;
      }
      let componentPosition = Matrix.GetTranslation(this.camera.GetLocalToWorld());
      if this.ViewDistance(componentPosition, activePosition) <= 0.55
        || this.ViewDistance(this.lastPosition, activePosition) <= 0.55 {
        if !this.viewConfirmed {
          this.viewConfirmed = true;
          this.RefreshBody();
          this.ShowHints();
          Info("BathroomCamera", "interaction view confirmed");
        }
      } else if now < this.seatHandoffUntil {
        this.viewConfirmed = false;
        if now >= this.visibleAfter {
          // The workspot can switch the active view while this component is still enabled.
          this.camera.Deactivate(0.0, false);
          this.camera.Activate(0.0, true);
          this.visibleAfter = now + 0.18;
          Info("BathroomCamera", "reasserting the front view after toilet workspot camera takeover");
        }
      } else if now >= this.visibleAfter {
        if this.seatHandoffUntil == 0.0 && !this.reclaimed && !this.viewConfirmed {
          this.reclaimed = true;
          this.camera.Activate(0.0, true);
          this.visibleAfter = now + 0.35;
          Info("BathroomCamera", "retrying the interaction camera cut");
        } else {
          this.Decline(s"view mismatch; active (\(activePosition.X), \(activePosition.Y), \(activePosition.Z)), component (\(componentPosition.X), \(componentPosition.Y), \(componentPosition.Z))");
        }
      }
      return;
    }
    let position: Vector4;
    let facing = toilet ? this.viewHeading : this.viewHeading * -1.0;
    let right = new Vector4(facing.Y, -facing.X, 0.0, 0.0);
    if !this.FindShot(target, facing, right, toilet, position) {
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
      player.QueueEvent(new ActivateTPPRepresentationEvent());
      this.SetBodyFeature(player, true);
      this.EnsureHead(player);
    }
    this.lastPosition = position;
    this.startOffset = position - target;
    this.reclaimed = false;
    this.seatHandoffUntil = 0.0;
    this.orbit = 0.0;
    this.lift = 0.0;
    this.zoom = 1.0;
    this.ApplyShot(position, target);
    this.camera.Activate(0.0, true);
    this.running = true;
    this.viewConfirmed = false;
    this.visibleAfter = now + 0.35;
    this.lastInputAt = now;
    this.loggedInput = false;
    this.loggedObstruction = false;
    Info("BathroomCamera", "interaction camera cut requested");
  }

  private func ApplyShot(position: Vector4, target: Vector4) {
    this.lastPosition = position;
    let localPosition = position - this.origin;
    localPosition.W = 1.0;
    this.camera.SetLocalPosition(localPosition);
    this.camera.SetLocalOrientation(Quaternion.BuildFromDirectionVector(Vector4.Normalize(target - position), Vector4.UP()));
    this.camera.SetFOV(61.0);
  }

  public func TickInput(devices: ref<ApartmentDevices>) {
    if !this.running || !this.viewConfirmed || !IsDefined(this.owner) || !IsDefined(this.camera) {
      return;
    }
    let now = this.Now();
    let elapsed = ClampF(now - this.lastInputAt, 0.008, 0.05);
    this.lastInputAt = now;
    let input: Vector4;
    if !devices.TXEX_ReadCameraInput(input) {
      return;
    }
    if !this.loggedInput {
      this.loggedInput = true;
      Info("BathroomCamera", "received foreground camera input");
    }
    if GameInstance.GetSystemRequestsHandler().IsGamePaused() {
      return;
    }
    let reset = input.W > 0.0;
    let orbit = reset ? 0.0 : this.orbit + input.X * elapsed * 2.0;
    let lift = reset ? 0.0 : ClampF(this.lift + input.Y * elapsed * 0.8, -0.30, 0.55);
    let zoom = reset ? 1.0 : ClampF(this.zoom + input.Z * elapsed * 0.8, 0.75, 1.80);
    let target = this.origin;
    let offset = this.startOffset;
    let direction = new Vector4(offset.X * CosF(orbit) - offset.Y * SinF(orbit),
      offset.X * SinF(orbit) + offset.Y * CosF(orbit), offset.Z, 0.0);
    let position = target + direction * zoom + new Vector4(0.0, 0.0, lift, 0.0);
    let side = Vector4.Normalize(new Vector4(direction.Y, -direction.X, 0.0, 0.0));
    if reset || this.HasClearView(target, side, position) {
      this.orbit = orbit;
      this.lift = lift;
      this.zoom = zoom;
      this.ApplyShot(position, target);
      this.visibleAfter = now + 0.12;
    } else if !this.loggedObstruction {
      this.loggedObstruction = true;
      Info("BathroomCamera", "camera movement stopped by room geometry");
    }
  }

  private func SetBodyFeature(player: ref<PlayerPuppet>, enabled: Bool) {
    let feature = new gameAnimFeature_TPPRepresentation();
    feature.IsActive = enabled;
    AnimationControllerComponent.ApplyFeature(player, n"TPPRepresentation", feature);
  }

  public func RefreshBody() {
    if this.running && IsDefined(this.owner) && IsDefined(this.representation) {
      this.SetBodyFeature(this.owner, true);
    }
  }

  private func EnsureHead(player: ref<PlayerPuppet>) {
    let tx = GameInstance.GetTransactionSystem(this.game);
    let slot = t"AttachmentSlots.TppHead";
    let current = tx.GetItemInSlot(player, slot);
    if IsDefined(current) {
      if NotEquals(ItemID.GetTDBID(current.GetItemID()), t"Items.PlayerFppHead") {
        return;
      }
      this.previousHead = current.GetItemID();
    }
    let record = Equals(player.GetResolvedGenderName(), n"Male") ? t"Items.PlayerMaTppHead" : t"Items.PlayerWaTppHead";
    let head = ItemID.CreateQuery(record);
    let supplied = !tx.HasItem(player, head);
    if supplied {
      tx.GiveItem(player, head, 1);
      if !tx.HasItem(player, head) {
        return;
      }
    }
    this.cameraHead = head;
    this.suppliedHead = supplied;
    if IsDefined(current) && !tx.RemoveItemFromSlot(player, slot) {
      return;
    }
    if !tx.AddItemToSlot(player, slot, head) {
      this.RestoreHead(player);
      this.cameraHead = new ItemID();
    }
  }

  private func RestoreHead(player: ref<PlayerPuppet>) {
    if !ItemID.IsValid(this.cameraHead) {
      return;
    }
    let tx = GameInstance.GetTransactionSystem(this.game);
    let slot = t"AttachmentSlots.TppHead";
    let current = tx.GetItemInSlot(player, slot);
    if IsDefined(current) && Equals(ItemID.GetTDBID(current.GetItemID()), ItemID.GetTDBID(this.cameraHead)) {
      tx.RemoveItemFromSlot(player, slot);
      current = tx.GetItemInSlot(player, slot);
    }
    if !IsDefined(current) && ItemID.IsValid(this.previousHead) && tx.HasItem(player, this.previousHead) {
      tx.AddItemToSlot(player, slot, this.previousHead);
    }
    if this.suppliedHead && (!IsDefined(current) || NotEquals(ItemID.GetTDBID(current.GetItemID()), ItemID.GetTDBID(this.cameraHead))) {
      tx.RemoveItem(player, this.cameraHead, 1);
    }
  }

  private func ShowHints() {
    if IsDefined(this.hint) {
      return;
    }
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

  public func Ready() -> Bool = this.declined || this.running && this.viewConfirmed;

  public func Failed() -> Bool = this.declined;

  private func ViewDistance(first: Vector4, second: Vector4) -> Float {
    let delta = first - second;
    delta.W = 0.0;
    return Vector4.Length(delta);
  }

  private func FindShot(target: Vector4, forward: Vector4, right: Vector4, toilet: Bool, out position: Vector4) -> Bool {
    let distances = toilet ? [0.80, 0.65, 1.00, 1.25] : [1.25, 0.95, 0.80, 0.65];
    for angle in [0.0, 0.14, -0.14, 0.28, -0.28] {
      let direction = forward * CosF(angle) + right * SinF(angle);
      let shoulder = new Vector4(direction.Y, -direction.X, 0.0, 0.0);
      for distance in distances {
        position = target + direction * distance + new Vector4(0.0, 0.0, distance * 0.27, 0.0);
        if this.HasClearView(target, shoulder, position) {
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
    this.viewConfirmed = false;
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
          if IsDefined(this.owner) {
            this.SetBodyFeature(this.owner, false);
            this.RestoreHead(this.owner);
          }
        }
        this.representation = null;
      }
      GameInstance.GetDynamicEntitySystem().DeleteEntity(this.entityID);
      this.entityID = new EntityID();
      this.deleteAt = 0.0;
      this.owner = null;
      this.camera = null;
      this.cameraHead = new ItemID();
      this.previousHead = new ItemID();
      this.suppliedHead = false;
    }
  }
}
