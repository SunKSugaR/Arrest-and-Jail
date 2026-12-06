// The vanilla warning widget forces uppercase. Preserve the authored case only
// for the message currently owned by AAJ; leave all other notifications alone.
@wrapMethod(WarningMessageGameController)
private final func UpdateWidgets() {
  wrappedMethod();
  let bridge = GameInstance.GetScriptableServiceContainer().GetService(n"AAJArrestBridge") as AAJArrestBridge;
  if this.m_simpleMessage.isShown && IsDefined(bridge) && bridge.OwnsNotice(this.m_simpleMessage.message) {
    inkTextRef.SetLetterCase(this.m_mainTextWidget, textLetterCase.OriginalCase);
  }
}
