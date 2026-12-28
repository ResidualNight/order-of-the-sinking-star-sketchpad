#pragma once
#include <windows.h>
#include "imgui.h"

namespace sketch {
// Runs on the existing serialized window/render path. No global input hooks.
// Windows does not always promote a pen (especially a secondary pointer)
// to mouse messages. Treat the explicit contact flag as authoritative.
struct PenInput {
 UINT32 id=0;
 int button=-1;
 POINT client{};
 ULONGLONG last=0;
 bool nearby=false;
 // Zero means no usable tip pressure. A contact never requires pressure.
 float pressure=0;

 // Same Windows pen signature used by the ImGui Win32 backend. Bit 7 is touch.
 static bool promotedMouse(LPARAM extra){return (extra&0xffffff80)==0xff515700;}
 bool owns(ULONGLONG now)const {return button>=0||(nearby&&now-last<180);}
 void position(ImGuiIO&io)const {
  io.AddMouseSourceEvent(ImGuiMouseSource_Pen);
  io.AddMousePosEvent(float(client.x),float(client.y));
 }
 void changeButton(ImGuiIO&io,int next){
  if(button==next)return;
  io.AddMouseSourceEvent(ImGuiMouseSource_Pen);
  if(button>=0)io.AddMouseButtonEvent(button,false);
  button=next;
  if(button>=0)io.AddMouseButtonEvent(button,true);
 }
 void reset(ImGuiIO&io){
  pressure=0;changeButton(io,-1);id=0;nearby=false;last=0;
 }
 // A real mouse click can follow pen-up before we accept WM_MOUSEMOVE again.
 // The Win32 backend queues button state only, so queue its client position first.
 void resumeMouse(ImGuiIO&io,LPARAM pos){
  reset(io);
  io.AddMouseSourceEvent(ImGuiMouseSource_Mouse);
  io.AddMousePosEvent(float(SHORT(LOWORD(pos))),float(SHORT(HIWORD(pos))));
 }
 bool feed(ImGuiIO&io,UINT msg,UINT32 pointer,POINT pos,POINTER_FLAGS flags,PEN_FLAGS pen,ULONGLONG now,UINT force=0){
  if(button>=0&&id!=pointer)return false;
  if(msg==WM_POINTERCAPTURECHANGED||msg==WM_POINTERLEAVE||(flags&POINTER_FLAG_CANCELED)){
   if(!nearby||id!=pointer)return false;
   reset(io);return true;
  }
  id=pointer;client=pos;nearby=true;last=now;position(io);
  const bool down=msg!=WM_POINTERUP&&(msg==WM_POINTERDOWN||(flags&POINTER_FLAG_INCONTACT));
  const bool eraser=(pen&(PEN_FLAG_ERASER|PEN_FLAG_INVERTED|PEN_FLAG_BARREL))!=0;
  pressure=down&&!eraser&&force<=1024?float(force)/1024.f:0.f;
  changeButton(io,down?(eraser?1:0):-1);
  return true;
 }
 bool handle(HWND hwnd,ImGuiIO&io,UINT msg,WPARAM wp,LPARAM lp){
  if(msg!=WM_POINTERDOWN&&msg!=WM_POINTERUPDATE&&msg!=WM_POINTERUP&&
     msg!=WM_POINTERENTER&&msg!=WM_POINTERLEAVE&&msg!=WM_POINTERCAPTURECHANGED)return false;
  const UINT32 pointer=GET_POINTERID_WPARAM(wp);
  if(msg==WM_POINTERCAPTURECHANGED||msg==WM_POINTERLEAVE)
   return feed(io,msg,pointer,{},0,0,GetTickCount64());
  POINTER_PEN_INFO info{};
  if(!GetPointerPenInfo(pointer,&info)){
   POINTER_INPUT_TYPE type=PT_POINTER;
   if(GetPointerType(pointer,&type)){
    if(type!=PT_PEN)return false;
   }else if(!nearby||pointer!=id)return false;
   info.pointerInfo.ptPixelLocation={LONG(SHORT(LOWORD(lp))),LONG(SHORT(HIWORD(lp)))};
   if(IS_POINTER_INCONTACT_WPARAM(wp))info.pointerInfo.pointerFlags|=POINTER_FLAG_INCONTACT;
   if(IS_POINTER_CANCELED_WPARAM(wp))info.pointerInfo.pointerFlags|=POINTER_FLAG_CANCELED;
   if(IS_POINTER_SECONDBUTTON_WPARAM(wp))info.penFlags|=PEN_FLAG_BARREL;
  }
  POINT point=info.pointerInfo.ptPixelLocation;
  if(!ScreenToClient(hwnd,&point)){reset(io);return false;}
  return feed(io,msg,pointer,point,info.pointerInfo.pointerFlags,info.penFlags,GetTickCount64(),
              (info.penMask&PEN_MASK_PRESSURE)?info.pressure:0);
 }
 void refresh(ImGuiIO&io)const {
  // Override the backend's optional GetCursorPos fallback after NewFrame.
  // This also covers games where WM_MOUSEMOVE is no longer delivered.
  if(owns(GetTickCount64()))position(io);
 }
};
}
