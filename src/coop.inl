// Included in ui.cpp to share the renderer helpers and upstream build targets.
bool App::freeKey(ImGuiKey key)const{
 for(int i=0;i<int(Action::Count);++i){
  auto b=bindings.get(Action(i));
  if(!b.mods&&(b.key==key||b.companion==key))return false;
 }
 return true;
}

void App::setCoop(bool enabled){
 if(coop==enabled)return;
 setEditing(false);
 coop=enabled;coopPaused=coopPanel=coopHidden=coopLaser=false;
 padOpening=padPointer=padLayout=padQuick=padWheel=padWheelVisible=false;
 padHeld=padHeldPrevious=padPrevious=0;padInput={};wantExit=false;
 trails.clear();bindings.clearInput();inputSuppressed=true;
 if(coop){tool=Kind::Stroke;setEditing(true);}
}

void App::releaseLaser(){
 if(!trails.empty()&&trails.back().release<0)trails.back().release=ImGui::GetTime();
}
void App::laserOverlay(ImDrawList*dl){
 const double now=ImGui::GetTime();
 while(!trails.empty()&&trails.front().release>=0&&now-trails.front().release>=2)trails.pop_front();
 for(auto&trail:trails){
  float alpha=trail.release<0?1.f:std::clamp(float((trail.release+2-now)/1.6),0.f,1.f);
  if(trail.points.empty())continue;
  auto tip=im(trail.points.back());
  if(trail.points.size()>1){
   std::vector<ImVec2> path;path.reserve(trail.points.size());
   for(auto p:trail.points)path.push_back(im(p));
   dl->AddPolyline(path.data(),int(path.size()),faded(IM_COL32(255,32,44,255),alpha*.26f),0,10*uiScale);
   dl->AddPolyline(path.data(),int(path.size()),faded(IM_COL32(255,42,51,255),alpha),0,4*uiScale);
   dl->AddPolyline(path.data(),int(path.size()),faded(IM_COL32(255,241,186,255),alpha*.9f),0,1.4f*uiScale);
  }
  dl->AddCircleFilled(tip,7*uiScale,faded(IM_COL32(255,25,41,255),.65f*alpha));
  dl->AddCircleFilled(tip,3*uiScale,faded(IM_COL32(255,248,197,255),alpha));
 }
}
bool App::laserInput(Point p,bool available,bool erase){
 auto&io=ImGui::GetIO();
 const bool contact=io.MouseDown[0];
 if(!available||!coopLaser||erase||!contact)releaseLaser();
 if(!coopLaser||erase)return false;
 if(available){
  const float s=uiScale;
  auto dl=ImGui::GetForegroundDrawList();
  if(contact&&(trails.empty()||trails.back().release>=0)){
   if(trails.size()>=48)trails.pop_front();
   trails.emplace_back();trails.back().points.push_back(p);
  }
  if(!trails.empty()&&trails.back().release<0){
   auto&pts=trails.back().points;
   if(pts.size()>=2048)pts.erase(pts.begin(),pts.begin()+256);
   if(distance(pts.back(),p)>.8f*s)pts.push_back(p);
  }
  dl->AddCircleFilled(im(p),13*s,IM_COL32(255,32,47,55));
  dl->AddCircleFilled(im(p),6*s,IM_COL32(255,32,47,255));
  dl->AddCircleFilled(im(p),2.5f*s,IM_COL32(255,250,230,255));
 }
 return true;
}

void App::coopBar(float w,float h){
 auto&io=ImGui::GetIO();const auto p=pt(io.MousePos);
 const double now=ImGui::GetTime();const float s=uiScale;
 io.MouseDrawCursor=true;
 if(coopPanel){panel();return;}
 panelMin=panelMax={-1,-1};
 const bool narrow=w<866*s;
 const float width=std::min(w-8*s,(narrow?450.f:842.f)*s);
 const float height=(narrow?88.f:49.f)*s;
 bool hovering=std::abs(p.x-w*.5f)<width*.5f&&p.y>=h-height-15*s&&p.y<h;
 if(!coopHidden&&hovering&&!drawing&&!numbering&&!erasing&&!io.MouseDown[0])toolbarUntil=now+2.6;
 if(coopHidden||now>=toolbarUntil){
  if(!coopHidden){
   auto dl=ImGui::GetForegroundDrawList();
   dl->AddRectFilled({w*.5f-42*s,h-7*s},{w*.5f+42*s,h-4*s},IM_COL32(252,216,143,155),2*s);
  }
  return;
 }
 ImGui::SetNextWindowPos({w*.5f,h-12*s},ImGuiCond_Always,{.5f,1.f});
 ImGui::SetNextWindowSize({width,height});
 ImGui::SetNextWindowBgAlpha(.91f);
 ImGui::PushStyleVar(ImGuiStyleVar_WindowPadding,{9*s,8*s});
 ImGui::PushStyleVar(ImGuiStyleVar_ItemSpacing,{5*s,5*s});
 ImGui::PushStyleVar(ImGuiStyleVar_FrameRounding,5*s);
 ImGui::PushStyleVar(ImGuiStyleVar_WindowRounding,10*s);
 ImGui::Begin("##TeamBar",nullptr,ImGuiWindowFlags_NoDecoration|ImGuiWindowFlags_NoMove|ImGuiWindowFlags_NoSavedSettings);
 auto pos=ImGui::GetWindowPos();panelMin=pt(pos);panelMax={pos.x+width,pos.y+height};
 auto button=[&](const char*title,bool active,float size){
  ImGui::SameLine();
  ImGui::PushStyleColor(ImGuiCol_Button,active?IM_COL32(122,86,36,255):IM_COL32(39,52,71,245));
  if(active)ImGui::PushStyleColor(ImGuiCol_Text,Pale);
  bool result=ImGui::Button(title,{size*s,33*s});
  if(active)ImGui::PopStyleColor();
  ImGui::PopStyleColor();return result;
 };
 ImGui::AlignTextToFramePadding();ImGui::TextColored(ImVec4(.51f,.91f,.78f,1),"双人");
 auto pick=[&](const char*name,Kind kind,bool laser=false){
  if(button(name,laser?coopLaser:!coopLaser&&tool==kind,laser?75:54)){
   finishGesture();cancelGesture();releaseLaser();coopLaser=laser;tool=kind;
  }
 };
 pick("画笔",Kind::Stroke);pick("激光笔",Kind::Stroke,true);
 pick("箭头",Kind::Arrow);pick("星标",Kind::Pin);pick("编号",Kind::Number);
 if(button(mapEnabled?"地图":"屏幕",mapEnabled,54))toggleMap();
 // The first colour starts the second row by omitting SameLine in narrow windows.
 for(int i=0;i<5;++i){
  if(!narrow||i)ImGui::SameLine();
  ImGui::PushID(i);auto c=ImGui::ColorConvertU32ToFloat4(colors[i]);
  if(ImGui::ColorButton("##ink",c,ImGuiColorEditFlags_NoTooltip|ImGuiColorEditFlags_NoDragDrop,{22*s,33*s})){colorIndex=i;coopLaser=false;}
  if(colorIndex==i&&!coopLaser)ImGui::GetWindowDrawList()->AddRect(ImGui::GetItemRectMin(),ImGui::GetItemRectMax(),Pale,4*s,0,2*s);
  ImGui::PopID();
 }
 if(button("撤销",false,54))document.undo();
 if(button("更多",false,54))coopPanel=true;
 if(button("隐藏",false,54))coopHidden=true;
 if(button("单人",false,54))setCoop(false);
 ImGui::End();ImGui::PopStyleVar(4);
}
