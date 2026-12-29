module TransmogEX.Locations

private class BathroomFade {
  private let panel: ref<inkRectangle>;
  private let root: wref<inkCompoundWidget>;
  private let opacity: Float;
  private let from: Float;
  private let target: Float;
  private let started: Float;
  private let holdUntil: Float;
  private let revealPending: Bool;

  public func Cover(now: Float) {
    this.holdUntil = 0.0;
    this.revealPending = false;
    if !IsDefined(this.panel) {
      let layer = GameInstance.GetInkSystem().GetLayer(n"inkHUDLayer");
      if !IsDefined(layer) {
        return;
      }
      this.root = layer.GetVirtualWindow();
      if !IsDefined(this.root) {
        return;
      }
      this.panel = new inkRectangle();
      this.panel.SetName(n"TXEX_BathroomFade");
      this.panel.SetAnchor(inkEAnchor.Fill);
      this.panel.SetTintColor(new HDRColor(0.0, 0.0, 0.0, 1.0));
      this.panel.SetOpacity(0.0);
      this.panel.Reparent(this.root);
    }
    this.Change(now, 1.0);
  }

  // A clothing acknowledgement can extend the blackout even when the pose
  // owner has already requested reveal in the same update.
  public func Hold(now: Float, duration: Float) {
    this.holdUntil = MaxF(this.holdUntil, now + duration);
  }

  public func Reveal(now: Float, opt cut: Bool) {
    if !IsDefined(this.panel) || this.target == 0.0 || this.revealPending { return; }
    this.revealPending = true;
    if cut { this.Hold(now, 0.12); }
  }

  private func Change(now: Float, opacity: Float) {
    if this.target != opacity {
      this.from = this.opacity;
      this.target = opacity;
      this.started = now;
    }
  }

  public func Covered() -> Bool = !IsDefined(this.panel) || this.opacity >= 1.0;

  public func Tick(now: Float) {
    if !IsDefined(this.panel) {
      return;
    }
    if this.revealPending && now >= this.holdUntil {
      this.revealPending = false;
      this.Change(now, 0.0);
    }
    let t = ClampF((now - this.started) / 0.38, 0.0, 1.0);
    this.opacity = this.from + (this.target - this.from) * (t * t * (3.0 - 2.0 * t));
    this.panel.SetOpacity(this.opacity);
    if t >= 1.0 && this.target == 0.0 {
      this.Close();
    }
  }

  public func Close() {
    if IsDefined(this.panel) && IsDefined(this.root) {
      this.root.RemoveChild(this.panel);
    }
    this.panel = null;
    this.opacity = 0.0;
    this.from = 0.0;
    this.target = 0.0;
    this.holdUntil = 0.0;
    this.revealPending = false;
  }
}
