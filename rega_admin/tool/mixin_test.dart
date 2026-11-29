// test.dart
class A with M {}
mixin M on A {
  void f() {}
}
void main() => A().f();
