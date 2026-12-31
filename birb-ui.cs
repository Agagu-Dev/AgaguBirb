using System; using System.Runtime.InteropServices; 
// Windows 的新版 UI 自動化介面。只有它能關掉「按按鈕前先把視窗叫到前面」（AutoSetFocus）。
// 介面順序固定，用不到的方法以 S3、S18 這種空位補齊，不能刪。
[ComImport, Guid("34723aff-0c9d-49d0-9896-7ab52df8cd8a"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface IUia2 {
  void S0(); void S1(); void S2();
  IUiaElement ElementFromHandle(IntPtr window);
  void S4(); void S5(); void S6(); void S7(); void S8(); void S9(); void S10(); void S11(); void S12(); void S13();
  void S14(); void S15(); void S16(); void S17();
  IUiaCondition CreateTrueCondition(); void S19();
  IUiaCondition CreatePropertyCondition(int property, [MarshalAs(UnmanagedType.Struct)] object value);
  void S21(); void S22(); void S23(); void S24(); void S25(); void S26(); void S27(); void S28(); void S29(); void S30();
  void S31(); void S32(); void S33(); void S34(); void S35(); void S36(); void S37(); void S38(); void S39(); void S40();
  void S41(); void S42(); void S43(); void S44(); void S45(); void S46(); void S47(); void S48(); void S49(); void S50();
  void S51(); void S52(); void S53(); void S54();
  int GetAutoSetFocus(); void SetAutoSetFocus(int on);
}
[ComImport, Guid("352ffba8-0973-437c-a61f-f64cafd81df9"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface IUiaCondition { }
[ComImport, Guid("14314595-b4bc-4055-95f2-58f2e42c9855"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface IUiaElements { int Length(); IUiaElement Get(int index); }
[ComImport, Guid("d22108aa-8ac5-49a5-837b-37bbb3d7591e"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface IUiaElement {
  void S0(); void S1();
  IUiaElement FindFirst(int scope, IUiaCondition condition);
  IUiaElements FindAll(int scope, IUiaCondition condition);
  void S4(); void S5(); void S6(); [return: MarshalAs(UnmanagedType.Struct)] object Property(int id); void S8(); void S9(); void S10(); void S11(); void S12();
  [return: MarshalAs(UnmanagedType.IUnknown)] object Pattern(int id);
  void S14(); void S15(); void S16(); void S17();
  int ControlType(); void S19();
  [return: MarshalAs(UnmanagedType.BStr)] string Name();
  void S21(); void S22(); void S23(); void S24();
  int IsEnabled();
  [return: MarshalAs(UnmanagedType.BStr)] string AutomationId();
}
[ComImport, Guid("fb377fbe-8ea6-46d5-9c73-6499642d3059"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface IUiaInvoke { void Invoke(); }
[ComImport, Guid("619be086-1f4e-4ee4-bafa-210128738730"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface IUiaExpand { void Expand(); void Collapse(); int State(); }

[ComImport, Guid("94cf8058-9b8d-4ab9-8bfd-4cd0a33c8c70"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface IUiaToggle { void Toggle(); int State(); }

[ComImport, Guid("a94cd8b1-0844-4cd6-9d2d-640537ab39e9"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface IUiaValue { void SetValue([MarshalAs(UnmanagedType.BStr)] string text); }

[ComImport, Guid("a8efa66a-0fda-421a-9194-38021f3578ea"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface IUiaSelect { void Select(); }

public class BirbButton {
  readonly IUiaElement element;
  public BirbButton(IUiaElement e) { element = e; }
  public string Name { get { return element.Name() ?? ""; } }
  public string Id { get { return element.AutomationId() ?? ""; } }
  public int Type { get { return element.ControlType(); } }
  public bool Enabled { get { return element.IsEnabled() != 0; } }
  public void Invoke() { ((IUiaInvoke)element.Pattern(10000)).Invoke(); }
  public bool CanInvoke { get { return element.Pattern(10000) != null; } }
  // 在螢幕上的位置：左、上、寬、高
  public double[] Rect { get { return element.Property(30001) as double[]; } }
  public void Select() { ((IUiaSelect)element.Pattern(10010)).Select(); }
  public void SetText(string text) { ((IUiaValue)element.Pattern(10002)).SetValue(text); }
  public bool CanToggle { get { return element.Pattern(10015) != null; } }
  public bool IsOn { get { return ((IUiaToggle)element.Pattern(10015)).State() == 1; } }
  public void Toggle() { ((IUiaToggle)element.Pattern(10015)).Toggle(); }
  public void Expand() { ((IUiaExpand)element.Pattern(10005)).Expand(); }
  public void Collapse() { ((IUiaExpand)element.Pattern(10005)).Collapse(); }
}
// 操作遊戲畫面上的按鈕，但不搶走目前視窗的焦點。
// 同一個程式裡不要再載入 UIAutomationClient，舊介面會讓焦點又被搶走。
public class BirbUi {
  readonly IUia2 uia; readonly IUiaElement root;
  public BirbUi(IntPtr window) {
    uia = (IUia2)Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("e22ad333-b25f-460c-83d0-0581107395c9")));
    uia.SetAutoSetFocus(0);
    root = uia.ElementFromHandle(window);
  }
  IUiaElement Find(string id) { return root.FindFirst(4, uia.CreatePropertyCondition(30011, id)); }
  public BirbButton ById(string id) {
    IUiaElement e = Find(id);
    return e == null ? null : new BirbButton(e);
  }
  // 列出某個區塊裡的所有元件；id 留空就是整個遊戲視窗
  public BirbButton[] All(string id) {
    IUiaElement scope = string.IsNullOrEmpty(id) ? root : Find(id);
    if (scope == null) return new BirbButton[0];
    IUiaElements found = scope.FindAll(4, uia.CreateTrueCondition());
    BirbButton[] list = new BirbButton[found.Length()];
    for (int i = 0; i < list.Length; i++) list[i] = new BirbButton(found.Get(i));
    return list;
  }
}