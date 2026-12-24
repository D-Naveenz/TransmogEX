module TransmogEX.Locations

private class BathroomFade {
  private let panel: ref<inkRectangle>;
  private let root: wref<inkCompoundWidget>;
  private let opacity: Float;
  private let from: Float;
  private let target: Float;
  private let started: Float;

  public func Cover(now: Float) {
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

  public func Reveal(now: Float) {
    this.Change(now, 0.0);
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
  }
}
