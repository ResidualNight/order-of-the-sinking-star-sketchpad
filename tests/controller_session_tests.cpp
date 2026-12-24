#include "controller_runtime.hpp"
#include "controller_probe.hpp"
#include "gamepad_bridge.hpp"
#include "ui.hpp"
#include <cassert>
#include <cstdio>
using namespace sketch;
using Set=void(WINAPI*)(DWORD,const XINPUT_STATE*,DWORD);
int main(int argc,char**argv){
 assert(argc==2);ImGui::CreateContext();auto&io=ImGui::GetIO();io.IniFilename=nullptr;io.LogFilename=nullptr;io.ConfigInputTrickleEventQueue=false;io.DisplaySize={1920,1080};io.DeltaTime=1.f/60;unsigned char*p;int w,h;io.Fonts->GetTexDataAsRGBA32(&p,&w,&h);io.AddMousePosEvent(-100,-100);
 auto module=LoadLibraryA(argv[1]);assert(module);auto setter=reinterpret_cast<Set>(GetProcAddress(module,"FixtureState"));assert(setter);probe::start(nullptr);auto game=reinterpret_cast<pad::GetState>(GetProcAddress(module,"XInputGetState"));assert(game);
 XINPUT_STATE raw{},out{};for(unsigned i=0;i<4;++i)setter(i,&raw,i==2?0:ERROR_DEVICE_NOT_CONNECTED);
 App app;auto frame=[&](bool foreground=true){controller::poll(app,foreground);ImGui::NewFrame();app.frame(1920,1080);ImGui::Render();if(app.wantExit){app.wantExit=false;app.setEditing(false);}controller::synchronize(app,foreground);};
 frame();assert(!app.editing);assert(game(2,&out)==0);
 raw.Gamepad.sThumbLX=16000;raw.Gamepad.bLeftTrigger=raw.Gamepad.bRightTrigger=220;setter(2,&raw,0);assert(game(2,&out)==0&&pad::openRequest()==3);frame();assert(app.editing&&app.padLayout&&app.padPointer&&app.padReady&&pad::capturing()&&!pad::openRequest());assert(app.document.marks.empty());
 raw.Gamepad.wButtons=XINPUT_GAMEPAD_A;setter(2,&raw,0);frame();assert(app.padQuick);
 raw.Gamepad.wButtons=0;setter(2,&raw,0);frame();frame();raw.Gamepad.wButtons=XINPUT_GAMEPAD_B;setter(2,&raw,0);frame();assert(app.editing&&!app.padQuick&&app.document.marks.empty());
 raw.Gamepad={};setter(2,&raw,0);frame();assert(app.padReady);app.gridRefresh.cancel();raw.Gamepad.bRightTrigger=255;setter(2,&raw,0);frame();assert(app.document.marks.size()==1);raw.Gamepad={};setter(2,&raw,0);frame();
 // A second connected pad must not take over a disconnected session owner.
 setter(2,&raw,ERROR_DEVICE_NOT_CONNECTED);raw.Gamepad.bRightTrigger=255;setter(0,&raw,0);Sleep(1050);frame();assert(app.editing&&!app.padInput.connected&&app.document.marks.size()==1);
 raw.Gamepad={};setter(2,&raw,0);frame();assert(app.padInput.connected);raw.Gamepad.wButtons=XINPUT_GAMEPAD_A;setter(2,&raw,0);frame();raw.Gamepad={};setter(2,&raw,0);frame();assert(app.padReady);app.padQuick=false;
 raw.Gamepad.wButtons=XINPUT_GAMEPAD_B;setter(2,&raw,0);frame();assert(!app.editing&&!pad::capturing());assert(game(2,&out)==0&&out.Gamepad.wButtons==0);raw.Gamepad={};setter(2,&raw,0);assert(game(2,&out)==0);frame();raw.Gamepad.sThumbLX=20000;setter(2,&raw,0);assert(game(2,&out)==0&&out.Gamepad.sThumbLX==20000);
 raw.Gamepad={};setter(2,&raw,0);frame();assert(game(2,&out)==0);raw.Gamepad.bLeftTrigger=raw.Gamepad.bRightTrigger=220;setter(2,&raw,0);assert(game(2,&out)==0&&pad::openRequest());frame(false);assert(!app.editing&&!pad::capturing()&&!pad::openRequest());assert(app.document.marks.size()==1);
 raw.Gamepad={};setter(2,&raw,0);frame();assert(game(2,&out)==0);raw.Gamepad.bLeftTrigger=raw.Gamepad.bRightTrigger=220;setter(2,&raw,0);assert(game(2,&out)==0&&pad::openRequest());setter(2,&raw,ERROR_DEVICE_NOT_CONNECTED);frame();assert(!app.editing&&!pad::openRequest());
 // Actual foreground cancellation of an already visible wheel must not clear.
 raw.Gamepad={};setter(2,&raw,0);frame();assert(game(2,&out)==0);raw.Gamepad.bLeftTrigger=raw.Gamepad.bRightTrigger=220;setter(2,&raw,0);assert(game(2,&out)==0&&pad::openRequest());frame();raw.Gamepad={};setter(2,&raw,0);frame();frame();assert(app.editing&&app.padReady);app.gridRefresh.cancel();auto before=app.document.snapshot();raw.Gamepad.wButtons=XINPUT_GAMEPAD_X;raw.Gamepad.sThumbLX=-14000;raw.Gamepad.sThumbLY=-30000;setter(2,&raw,0);for(int i=0;i<18;++i)frame();assert(app.padWheelVisible);frame(false);assert(!app.padWheel&&!app.editing&&!pad::capturing()&&app.document.marks.size()==before.marks.size());assert(game(2,&out)==0&&out.Gamepad.wButtons==0&&out.Gamepad.sThumbLX==0);
 raw.Gamepad={};setter(2,&raw,0);frame();assert(game(2,&out)==0);raw.Gamepad.bLeftTrigger=raw.Gamepad.bRightTrigger=220;setter(2,&raw,0);assert(game(2,&out)==0&&pad::openRequest());frame();raw.Gamepad={};setter(2,&raw,0);frame();frame();assert(app.padReady);app.gridRefresh.cancel();app.padCursor=app.document.marks[0].points[0];raw.Gamepad.bLeftTrigger=255;setter(2,&raw,0);frame();assert(app.document.marks.empty()&&app.erasing);frame(false);assert(!app.erasing&&!app.editing&&!pad::capturing());assert(app.document.undo()&&app.document.marks.size()==before.marks.size());
 // Same XInput endpoint serves the game throughout a mouse gesture. Compare packet
 // numbers as well as every button, both triggers and both sticks.
 raw={};setter(2,&raw,0);game(2,&out);frame();frame();
 auto key=[&](ImGuiKey k){io.AddKeyEvent(k,true);frame();io.AddKeyEvent(k,false);frame();frame();};
 auto passthrough=[&](){
  assert(game(2,&out)==ERROR_SUCCESS);
  assert(!memcmp(&raw,&out,sizeof(raw))&&!pad::capturing()&&!pad::openRequest());
  assert(!app.padPointer&&!app.padWheel&&!app.padLayout&&!app.padQuick);
 };
 assert(app.bindings.assign(Action::Pen,{ImGuiKey_F8}));key(ImGuiKey_F8);assert(!app.coop);
 app.bindings.reset();
 raw.dwPacketNumber=64;raw.Gamepad.sThumbLX=21000;setter(2,&raw,0);
 key(ImGuiKey_F8);assert(app.coop&&app.editing&&!app.coopHidden);app.gridRefresh.cancel();
 passthrough(); // A stick already controlling gameplay must not get fenced.
 auto markCount=app.document.marks.size();
 raw.dwPacketNumber=65;raw.Gamepad={WORD(XINPUT_GAMEPAD_A|XINPUT_GAMEPAD_B|XINPUT_GAMEPAD_X|XINPUT_GAMEPAD_Y),230,240,20000,-30000,27890,19500};setter(2,&raw,0);
 for(int i=0;i<20;++i){passthrough();frame();}
 key(ImGuiKey_E);assert(app.coopHidden&&app.editing);passthrough();
 auto stroke=[&](){
  io.AddMousePosEvent(680,480);frame();io.AddMouseButtonEvent(0,true);frame();
  for(int i=0;i<25;++i){
   raw.dwPacketNumber++;raw.Gamepad.sThumbLX=SHORT(23000-i*1000);setter(2,&raw,0);
   io.AddMousePosEvent(680+i*4.f,480+i*2.f);frame();passthrough();
  }
  io.AddMouseButtonEvent(0,false);frame();frame();
 };
 stroke();assert(app.document.marks.size()==markCount+1&&app.document.marks.back().points.size()>12);
 assert(app.bindings.assign(Action::Pen,{ImGuiKey_L}));key(ImGuiKey_L);assert(!app.coopLaser);
 app.bindings.reset();
 key(ImGuiKey_L);assert(app.coopLaser);stroke();assert(app.trails.size()==1&&app.document.marks.size()==markCount+1);
 for(int i=0;i<128;i++)frame();
 assert(app.trails.empty());assert(app.document.undo()&&app.document.marks.size()==markCount);
 key(ImGuiKey_B);assert(!app.coopLaser);key(ImGuiKey_E);assert(!app.coopHidden&&app.editing);
 for(int i=0;i<270;i++)frame();assert(app.panelMax.x<0);
 key(ImGuiKey_E);assert(app.panelMax.x>0);passthrough();
 key(ImGuiKey_Escape);assert(app.coopPaused&&!app.editing);passthrough();
 frame(false);frame();assert(!app.editing&&app.coopPaused);
 key(ImGuiKey_E);assert(app.editing&&!app.coopPaused);passthrough();
 frame(false);assert(!app.editing&&app.coop);passthrough();frame();frame();assert(app.editing);passthrough();
 setter(2,&raw,ERROR_DEVICE_NOT_CONNECTED);frame();assert(app.coop&&app.editing&&!app.padPointer);setter(2,&raw,0);frame();passthrough();
 raw={};setter(2,&raw,0);key(ImGuiKey_F8);assert(!app.coop&&!app.editing);
 key(ImGuiKey_E);assert(app.editing&&pad::capturing());key(ImGuiKey_E);assert(!app.editing&&!pad::capturing());
 game(2,&out);frame();raw.Gamepad.bLeftTrigger=raw.Gamepad.bRightTrigger=240;setter(2,&raw,0);assert(game(2,&out)==0&&pad::openRequest());frame();assert(app.padPointer&&pad::capturing());
 // Entry triggers and other controls owned by solo drawing must not reach
 // gameplay on F8. Other controls remain usable without waiting for all of them.
 raw.Gamepad.wButtons=XINPUT_GAMEPAD_X;raw.Gamepad.sThumbLX=21000;setter(2,&raw,0);
 key(ImGuiKey_F8);assert(app.coop&&app.editing&&!pad::capturing()&&!pad::openRequest());
 auto fenced=[&](){
  assert(game(2,&out)==0&&out.Gamepad.wButtons==0&&out.Gamepad.sThumbLX==0);
  assert(!out.Gamepad.bLeftTrigger&&!out.Gamepad.bRightTrigger);
 };
 fenced();
 raw.Gamepad.wButtons|=XINPUT_GAMEPAD_B;raw.Gamepad.bLeftTrigger=0;raw.Gamepad.sThumbRX=17000;setter(2,&raw,0);
 assert(game(2,&out)==0&&out.Gamepad.wButtons==XINPUT_GAMEPAD_B&&out.Gamepad.sThumbRX==17000);
 assert(!out.Gamepad.sThumbLX&&!out.Gamepad.bRightTrigger);
 raw.Gamepad.bLeftTrigger=210;setter(2,&raw,0);
 assert(game(2,&out)==0&&out.Gamepad.bLeftTrigger==210&&!out.Gamepad.bRightTrigger);
 setter(2,&raw,ERROR_DEVICE_NOT_CONNECTED);assert(game(2,&out)==ERROR_DEVICE_NOT_CONNECTED);
 setter(2,&raw,0);fenced();assert(!out.Gamepad.sThumbRX);
 raw={};raw.dwPacketNumber=101;setter(2,&raw,0);passthrough();
 raw.dwPacketNumber=102;raw.Gamepad.bLeftTrigger=raw.Gamepad.bRightTrigger=240;setter(2,&raw,0);passthrough();
 // A normal solo exit may already have armed its fence before switching.
 raw={};setter(2,&raw,0);key(ImGuiKey_F8);key(ImGuiKey_E);assert(pad::capturing());
 raw.Gamepad.sThumbLX=21000;setter(2,&raw,0);key(ImGuiKey_E);assert(!app.editing&&!pad::capturing());
 fenced();key(ImGuiKey_F8);assert(app.coop);fenced();
 raw.Gamepad={};setter(2,&raw,0);passthrough();
 raw.dwPacketNumber=103;raw.Gamepad.sThumbLX=21000;setter(2,&raw,0);passthrough();
 std::puts("PASS: cooperative mode preserves held solo controls until release, including reconnect and pre-existing fences");
 std::puts("PASS: cooperative XInput packet equality during simultaneous mouse strokes, toolbar, laser expiry/history, focus, reconnect, solo capture and LT+RT restoration");
 controller::cancel(app);pad::remove();ImGui::DestroyContext();std::puts("controller session: slot-2 trigger entry, no opening paint, draw, B exit, release/movement, pending focus loss and disconnect passed");
}
