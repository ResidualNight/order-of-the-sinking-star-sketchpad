#include "pad_icons.hpp"
#include "ui.hpp"
#include <cstdio>
#include <utility>
#include <map>
namespace sketch {
static ImVec2 im(Point p){return{p.x,p.y};}
static Point pt(ImVec2 p){return{p.x,p.y};}
static ImU32 faded(uint32_t c,float alpha){return(c&0xffffffu)|(uint32_t(std::clamp(alpha,0.f,1.f)*255)<<24);}
static constexpr ImU32 Gold=IM_COL32(224,190,109,255),Pale=IM_COL32(245,225,173,255);
#include "coop.inl"
static bool cameraMappingControls(const CameraOption& option,int& aspect,int& fit,bool automatic=false){
 bool changed=false;
 if(option.scenePose)changed=ImGui::Combo("游戏画面比例",&aspect,"跟随窗口\0" "16:9\0" "16:10\0" "4:3\0" "5:4\0" "21:9 (2560x1080)\0" "21:9 (3440x1440)\0" "32:9\0");
 else if(option.aspectUnverified)ImGui::TextWrapped("内部渲染比例与窗口不同，请检查下方显示方式。");
 changed=ImGui::Combo("显示方式",&fit,"铺满窗口\0居中黑边\0居中裁剪\0")||changed;
 ImGui::TextWrapped(automatic?"按游戏实际画面选择；有黑边时，场景相机先选游戏画面比例。调整立即生效，仅本次有效。":"按游戏实际画面选择；有黑边时，场景相机先选游戏画面比例。仅本次有效，贴合后再采用。");
 return changed;
}
static void keycap(ImDrawList* dl,ImVec2 a,ImVec2 b,const char* key,bool on=false){
 dl->AddRectFilled({a.x+2,a.y+3},{b.x+2,b.y+3},IM_COL32(0,0,0,95),5);
 dl->AddRectFilled(a,b,on?IM_COL32(73,66,39,250):IM_COL32(22,32,48,250),5);
 dl->AddRect(a,b,IM_COL32(104,83,43,255),5,0,2);
 dl->AddRect({a.x+2,a.y+2},{b.x-2,b.y-2},on?Pale:Gold,3,0,1.3f);
 dl->AddLine({a.x+5,a.y+5},{b.x-5,a.y+5},IM_COL32(255,239,160,90),1);
 float font=ImGui::GetFontSize()*.86f;auto sz=ImGui::GetFont()->CalcTextSizeA(font,1e6,0,key);if(sz.x>b.x-a.x-8){font*=(b.x-a.x-8)/sz.x;sz=ImGui::GetFont()->CalcTextSizeA(font,1e6,0,key);}
 dl->AddText(ImGui::GetFont(),font,{(a.x+b.x-sz.x)*.5f,(a.y+b.y-sz.y)*.5f-1},on?IM_COL32(255,237,126,255):Gold,key);
}
static bool row(const char* id,const char* key,const char* text,bool on=false){
 float s=ImGui::GetFontSize()/19.f;ImVec2 p=ImGui::GetCursorScreenPos();float h=34*s,w=ImGui::GetContentRegionAvail().x;
 bool clicked=ImGui::InvisibleButton(id,{w,h});auto dl=ImGui::GetWindowDrawList();if(ImGui::IsItemHovered())dl->AddRectFilled(p,{p.x+w,p.y+h},IM_COL32(215,181,97,22),3);
 keycap(dl,{p.x+2*s,p.y+3*s},{p.x+76*s,p.y+30*s},key,on);
 dl->AddText({p.x+89*s,p.y+7*s},on?Pale:IM_COL32(193,194,188,255),text);if(on)dl->AddCircleFilled({p.x+w-8*s,p.y+17*s},2.8*s,Gold);
 return clicked;
}
bool App::setEditing(bool enabled){
 if(editing==enabled)return false;
 editing=enabled;
 padEntrySample=enabled&&padOpening;padFenceButtons=0;padFenceLT=padFenceRT=padFenceLeft=padFenceRight=false;
 if(enabled){
  if(coop){padOpening=false;toolbarUntil=ImGui::GetTime()+4;}
  padLayout=!coop&&(padUiMode==2||(padUiMode==0&&padOpening));padPointer=padOpening;padReady=false;padQuick=false;padConfirmClear=false;padEraseTool=false;
  if(padOpening&&!padUsed){tool=Kind::Pin;padUsed=true;}padOpening=false;
  if(gridPinned&&grid.usable()){gridConfirmed=!levelPaused;status=levelPaused?"等待关卡确认，暂时保留当前网格":"已保留本次采用的网格与吸附";}
  else if(!gridRefresh.requested)requestGrid();
 }
 else{trails.clear();resetPadGesture();padQuick=false;padConfirmClear=false;finishGesture();cancelGesture();cancelCameraPicker();reportOpen=false;settingsOpen=false;capturingBinding=-1;captureKey=ImGuiKey_None;}
 return true;
}
void App::requestGrid(bool resized){
 mapScene=false;
 finishGesture();cancelGesture();cancelCameraPicker(false);
 gridPreferScene=true;
 gridRecoveryActive=gridRecoveryScene=false;
 recoveryOption.reset();recoveryAspect=recoveryFit=0;
 gridConfirmed=gridPinned=false;grid.valid=false;gridFromGame=false;gridDirectionPending=false;gridRefresh.request(resized);
 status=gridLevelSettling?"正在等待切关相机稳定，随后自动定位并启用吸附":resized?"画面尺寸已变化，等待稳定后自动定位网格":"正在按游戏数据定位网格";
}
void App::resize(float w,float h){
 if(!std::isfinite(w)||!std::isfinite(h)||w<=0||h<=0)return;
 if(oldWidth>0&&oldHeight>0&&(w!=oldWidth||h!=oldHeight)){
  trails.clear();float sx=w/oldWidth,sy=h/oldHeight;
  finishGesture();document.rescale(sx,sy);
  grid.origin={grid.origin.x*sx,grid.origin.y*sy};grid.u={grid.u.x*sx,grid.u.y*sy};grid.v={grid.v.x*sx,grid.v.y*sy};
  requestGrid(true);
 }
 oldWidth=w;oldHeight=h;
}
void App::rejectGameGrid(ErrorId error){
 mapScene=false;
 gridRecoveryActive=gridRecoveryScene=false;
 recoveryOption.reset();
 gridRefresh.finish();gridConfirmed=gridPinned=false;grid.valid=false;gridFromGame=false;gridDirectionPending=false;pickerPreviousPinned=false;pickerPreviousGrid={};
 status=errorMessage(error==ErrorId::None?ErrorId::UnknownGameGrid:error);
}
bool App::observeLevel(const LevelIdentity* identity,uint64_t now){
 bool changed=levelWatch.observe(identity,now);
 if(changed){
  lockHeight.reset();terrain.reset();
  trails.clear();finishGesture();cancelGesture();if(autoClearOnLevel)document.clear();
  levelPaused=false;gridLevelSettling=true;requestGrid();
  status=autoClearOnLevel?"已切换关卡，标注已清除，编号从 1 开始；可撤销":"已切换关卡，按设置保留标注，正在重新定位网格";
 }else if(levelWatch.transitioning()){
  if(!levelPaused){finishGesture();cancelGesture();cancelCameraPicker();gridConfirmed=false;gridFromGame=false;gridDirectionPending=false;gridRefresh.cancel();levelPaused=true;}
 }else if(levelPaused&&levelWatch.available&&levelWatch.known){
  levelPaused=false;if(gridPinned&&grid.usable()){gridConfirmed=true;status="已恢复本次采用的网格与吸附";}else requestGrid();
 }
 return changed;
}
void App::acceptDetection(const Detection&r){gridRefresh.finish();if(r.grid.usable()&&r.grid.confidence>=.55f){grid=r.grid;gridFromGame=false;gridDirectionPending=false;gridConfirmed=true;status="已识别网格，请检查格子中心；可随时手动调整";}else if(r.grid.usable()&&!gridConfirmed){grid=r.grid;gridFromGame=false;gridDirectionPending=false;gridConfirmed=false;status=errorMessage(ErrorId::ImageGridUnconfirmed);}else{status=errorMessage(ErrorId::ImageGridUnreliable);if(gridConfirmed)status+="；保留当前网格";}}
void App::acceptGameGrid(const Grid& result,int category,float width,float height,float planeZ){
 gridRecoveryActive=gridRecoveryScene=false;
 recoveryOption.reset();
 if(!result.usable()||category<0||category>=int(gridDirections.size())||!std::isfinite(width)||!std::isfinite(height)||width<=0||height<=0){rejectGameGrid(ErrorId::ProjectedGridInvalid);return;}
 finishGesture();cancelGesture();cancelCameraPicker(false);gridRefresh.finish();gridPinned=false;gridLevelSettling=false;
 gameGridBase=result;gridOutputWidth=width;gridOutputHeight=height;gridDirectionCategory=category;gridPlaneZ=planeZ;gridFromGame=true;
 int saved=gridDirections[category];gridDirection=saved>=0?saved:0;
 grid=result.reflected(width,height,(gridDirection&1)!=0,(gridDirection&2)!=0);
 gridDirectionPending=saved<0;gridConfirmed=!gridDirectionPending;
 if(gridDirectionPending){gridEnabled=true;status="相机方向待确认，请在网格精调中调整方向后确认；暂不启用吸附与染色";}
 else if(category||gridDirection)status="已应用记住的网格方向，可在网格精调中调整";
 else status=gridPlaneOverride?"已按游戏数据定位，使用指定高度层":"已按游戏数据定位，使用当前角色所在高度层";
}
void App::adjustGridDirection(int direction){
 if(levelPaused||!gridFromGame||!gameGridBase.usable()||direction<0||direction>3)return;
 finishGesture();cancelGesture();gridDirection=direction;
 grid=gameGridBase.reflected(gridOutputWidth,gridOutputHeight,(direction&1)!=0,(direction&2)!=0);
 gridDirectionPending=true;gridConfirmed=false;status="请检查网格是否贴合，确认后记住方向并启用吸附与染色";
}
void App::confirmGridDirection(){
 if(levelPaused||!gridFromGame||!grid.usable()||gridDirectionCategory<0||gridDirectionCategory>=int(gridDirections.size()))return;
 finishGesture();cancelGesture();gridDirections[gridDirectionCategory]=gridDirection;gridDirectionPending=false;gridConfirmed=true;
 status="已确认网格方向，重启游戏后仍记住选择";inputSuppressed=true;
}
void App::startCameraPicker(){
 pickerAspect=pickerFit=0;
 if(!cameraPickerOpen){pickerPreviousPinned=gridPinned&&grid.usable();pickerPreviousGrid=pickerPreviousPinned?grid:Grid{};}
 // Keep the pinned grid's mapping source across picker refresh/cancel too.
 if(!pickerPreviousPinned){gridRecoveryActive=gridRecoveryScene=false;recoveryOption.reset();recoveryAspect=recoveryFit=0;}
 finishGesture();cancelGesture();gridRefresh.cancel();gridConfirmed=gridPinned=false;gridFromGame=false;gridDirectionPending=false;grid.valid=false;gridEnabled=true;
 cameraPickerOpen=true;pickerRefreshRequested=pickerCollecting=true;
 cameraOptions.clear();selectedCamera=-1;pickerFlip=0;pickerHeightOverride=false;pickerZ=gridPlaneZ;pickerPlaceFrames=4;
 status="正在采集相机候选，请保持当前视角";
}
void App::cancelCameraPicker(bool restorePrevious){
 if(!cameraPickerOpen)return;
 bool restore=restorePrevious&&pickerPreviousPinned&&pickerPreviousGrid.usable();
 cameraPickerOpen=false;pickerRefreshRequested=pickerCollecting=false;
 cameraOptions.clear();selectedCamera=-1;gridPinned=restore;gridConfirmed=restore&&!levelPaused;gridFromGame=false;
 if(restore)grid=pickerPreviousGrid;else {grid.valid=false;gridRecoveryActive=gridRecoveryScene=false;recoveryOption.reset();recoveryAspect=recoveryFit=0;}
 pickerPreviousGrid={};pickerPreviousPinned=false;inputSuppressed=true;
 status=restore?"已取消选择，保留原网格与吸附":"已取消临时选择相机";
}
const CameraOption* App::selectedCameraOption()const{
 return selectedCamera>=0&&size_t(selectedCamera)<cameraOptions.size()?&cameraOptions[size_t(selectedCamera)]:nullptr;
}
void App::selectCamera(int index){
 if(index<0||size_t(index)>=cameraOptions.size())return;
 selectedCamera=index;pickerFlip=0;pickerAspect=pickerFit=0;if(!pickerHeightOverride)pickerZ=cameraOptions[size_t(index)].suggestedZ;
}
void App::acceptCameraOptions(const std::vector<CameraOption>& options,float width,float height){
 if(!cameraPickerOpen)return;
 pickerRefreshRequested=pickerCollecting=false;
 pickerWidth=width;pickerHeight=height;cameraOptions.assign(options.begin(),options.begin()+std::min(options.size(),size_t(24)));selectedCamera=-1;
 if(cameraOptions.empty()){failCameraPicker(ErrorId::CameraNotFound);return;}
 selectCamera(0);status="切换候选检查网格，贴合后点击本次采用";
}
void App::acceptCameraRecoveryOptions(const std::vector<CameraOption>& options,float width,float height){
 if(levelPaused||cameraPickerOpen)return;
 finishGesture();cancelGesture();gridRefresh.finish();
 for(const auto& option:options){auto preview=cameraOptionGrid(option,width,height,option.suggestedZ,0);if(!preview.usable())continue;
  grid=preview;gridConfirmed=gridPinned=gridEnabled=true;gridFromGame=gridDirectionPending=false;
  gridLevelSettling=false;
  gridRecoveryActive=true;gridRecoveryScene=option.scenePose;
  mapScene=option.scenePose;mapZ=option.suggestedZ;mapFlip=mapAspect=mapFit=0;
  recoveryOption=std::make_unique<CameraOption>(option);recoveryAspect=recoveryFit=0;
  gridOutputWidth=width;gridOutputHeight=height;
  status="已自动采用候选网格并启用吸附；可在网格精调中调整，或使用临时选择相机";inputSuppressed=true;return;
 }
 rejectGameGrid(ErrorId::ProjectedGridInvalid);
}
bool App::updateRecoveryMapping(int aspect,int fit){
 if(!gridRecoveryActive||!recoveryOption||levelPaused||cameraPickerOpen)return false;
 auto mapped=cameraOptionGrid(*recoveryOption,gridOutputWidth,gridOutputHeight,recoveryOption->suggestedZ,0,aspect,CameraFit(fit));
 if(!mapped.usable()){status=errorMessage(ErrorId::ProjectedGridInvalid)+"；保留当前网格与显示方式";return false;}
 finishGesture();cancelGesture();
 mapScene=recoveryOption->scenePose;mapAspect=aspect;mapFit=fit;
 recoveryAspect=aspect;recoveryFit=fit;grid=mapped;gridConfirmed=gridPinned=true;inputSuppressed=true;
 status="已更新显示方式，网格与吸附已保留";return true;
}
Grid App::cameraPickerPreview()const{
 auto option=selectedCameraOption();if(!cameraPickerOpen||!option)return {};
 return cameraOptionGrid(*option,pickerWidth,pickerHeight,pickerHeightOverride?pickerZ:option->suggestedZ,pickerFlip,pickerAspect,CameraFit(pickerFit));
}
bool App::adoptCameraPreview(){
 if(!cameraPickerOpen||pickerCollecting)return false;
 // This is explicit manual confirmation of the displayed snapshot. Never
 // reread its transient source address or replace the chosen projection.
 auto preview=cameraPickerPreview();if(!preview.usable())return false;
 auto option=selectedCameraOption();
 mapScene=option->scenePose;mapZ=pickerHeightOverride?pickerZ:option->suggestedZ;
 mapFlip=pickerFlip;mapAspect=pickerAspect;mapFit=pickerFit;
 finishGesture();cancelGesture();cancelCameraPicker(false);grid=preview;gridPinned=true;gridConfirmed=!levelPaused;gridEnabled=true;
 gridFromGame=false;gridDirectionPending=false;gridRefresh.cancel();
 gridLevelSettling=false;++cameraPreviewAdoptions;
 status=levelPaused?"已采用当前预览，等待关卡确认后恢复吸附":"已采用当前预览，网格与吸附已保留";return true;
}
void App::failCameraPicker(ErrorId error){
 if(!cameraPickerOpen)return;
 pickerRefreshRequested=pickerCollecting=false;gridConfirmed=false;
 status=errorMessage(error==ErrorId::None?ErrorId::CameraNotFound:error);
 if(error==ErrorId::CameraNotFound||error==ErrorId::FreshCameraFrameUnavailable||error==ErrorId::CameraOrientationInvalid)
  status=std::string("[")+errorInfo(error).code+"] 未取得可用的新相机候选，请返回普通游戏视角后刷新候选";
}
bool App::hasReportableError()const{return status.rfind("[SS-",0)==0||gameBuildWarning!=ErrorId::None||!reportError.empty();}
void App::openErrorReport(){
 if(!hasReportableError())return;
 finishGesture();cancelGesture();
 if(status.rfind("[SS-",0)==0)reportError=status;
 else if(reportError.empty()&&gameBuildWarning!=ErrorId::None)reportError=errorMessage(gameBuildWarning);
 reportOpen=true;inputSuppressed=true;
}
void App::checkReportCamera(){reportOpen=false;startCameraPicker();inputSuppressed=true;}
ReportDiagnostics App::reportDiagnostics()const{
 auto result=reportContext;result.error=reportError.empty()?status:reportError;result.status=status;
 result.compatibility=gameBuildWarning==ErrorId::None?"未报告版本兼容警告":errorMessage(gameBuildWarning);
 result.cameraKey=bindings.label(Action::Calibrate);result.cameraChoices=cameraOptions.size();
 result.levelPaused=levelPaused;result.gridPinned=gridPinned;result.gridConfirmed=gridConfirmed;
 if(levelWatch.known&&levelWatch.current.valid())result.level=levelWatch.current.name+" ("+std::to_string(levelWatch.current.columns)+" x "+std::to_string(levelWatch.current.rows)+")";
 return result;
}
void App::reportButton(){if(hasReportableError()&&ImGui::Button("汇报错误"))openErrorReport();}
void App::errorReportPanel(float w,float h){
 if(!reportOpen)return;float s=uiScale;
 ImGui::SetNextWindowPos({w*.5f,h*.5f},ImGuiCond_Always,{.5f,.5f});
 ImGui::SetNextWindowSize({std::max(1.f,std::min(480*s,w-16*s)),std::max(1.f,std::min(440*s,h-16*s))},ImGuiCond_Always);
 if(ImGui::Begin("汇报错误",&reportOpen,ImGuiWindowFlags_NoSavedSettings|ImGuiWindowFlags_NoResize|ImGuiWindowFlags_NoCollapse)){
  ImGui::TextWrapped("请先返回普通游戏视角，再使用临时选择相机，确认是否能检测到相机候选。");
  ImGui::TextWrapped("默认按键：Shift+G；当前按键：%s",bindings.label(Action::Calibrate).c_str());
  if(ImGui::Button("先检查相机"))checkReportCamera();
  ImGui::Separator();
  ImGui::TextWrapped("若依旧无法检测或网格无法贴合，请将游戏目录中的 StarSketch.log 作为附件发送至：");
  ImGui::TextUnformatted(FeedbackAddress);
  ImGui::TextWrapped("可一键复制分辨率、运行环境和报错信息，粘贴到邮件正文，并补充触发操作。日志仍需作为附件发送。");
  ImGui::BeginDisabled(reportBusy);
  if(ImGui::Button(reportBusy?"正在处理...":"一键复制诊断信息",{0,30*s})){reportCopyRequested=true;reportFeedback.clear();}
  if(ImGui::Button("打开游戏目录并复制邮箱",{0,30*s})){reportRequested=true;reportFeedback.clear();}
  ImGui::EndDisabled();
  if(!reportFeedback.empty())ImGui::TextWrapped("%s",reportFeedback.c_str());
  ImGui::Separator();ImGui::TextWrapped("当前错误：%s",reportError.c_str());
  if(ImGui::Button("关闭")){reportOpen=false;inputSuppressed=true;}
 }
 ImGui::End();
}
void App::finishGesture(){if(erasing&&eraseChanged)document.record(eraseBefore);erasing=false;eraseChanged=false;padEraseConnected=false;if(numbering&&numberChanged)document.record(numberBefore);numbering=false;numberChanged=false;numberConnected=false;numberedCells.clear();}
void App::restartNumbers(){if(padPointer)resetPadGesture();else{finishGesture();cancelGesture();}document.restartNumbers();status="后续编号从 1 开始，已保留现有编号";inputSuppressed=true;}
void App::numberCells(Point cell){
 if(terrainActive&&terrainGap){numberConnected=false;return;}
 int z=terrainActive?int(document.target->z):0;
 if(numberHeight!=z)numberConnected=false;
 numberHeight=z;
 Point offset=document.target?grid.anchor:Point{};
 cell=cell+offset;
 if(!std::isfinite(cell.x)||!std::isfinite(cell.y)||std::abs(cell.x)>1e6f||std::abs(cell.y)>1e6f){numberConnected=false;return;}
 Point from=numberConnected?numberLast:cell;
 int x=int(std::round(from.x)),y=int(std::round(from.y)),endX=int(std::round(cell.x)),endY=int(std::round(cell.y));
 int steps=std::abs(endX-x)+std::abs(endY-y);
 // An ill-conditioned inverse must not generate an unbounded batch of marks.
 if(steps>4096){numberConnected=false;return;}
 auto append=[&](){
  if(terrainActive&&!terrain->has(x,y,z))return;
  Point position=grid.at(float(x)-offset.x,float(y)-offset.y);if(!std::isfinite(position.x)||!std::isfinite(position.y)||!numberedCells.insert({x,y,z}).second)return;
  Mark mark;mark.kind=Kind::Number;mark.points={position};mark.radius=numberRadius*uiScale;mark.color=selectedColor();document.appendToGesture(std::move(mark));numberChanged=true;
 };
 append();float dx=cell.x-from.x,dy=cell.y-from.y;int sx=dx>0?1:-1,sy=dy>0?1:-1;
 float tx=dx!=0?(float(x)+sx*.5f-from.x)/dx:INFINITY,ty=dy!=0?(float(y)+sy*.5f-from.y)/dy:INFINITY;
 float stepX=dx!=0?1/std::abs(dx):INFINITY,stepY=dy!=0?1/std::abs(dy):INFINITY;
 // Traverse exact half-cell boundaries. A diagonal corner enters only the diagonal cell.
 for(int i=0;i<steps&&(x!=endX||y!=endY);++i){
  if(std::abs(tx-ty)<1e-6f){x+=sx;y+=sy;tx+=stepX;ty+=stepY;}
  else if(tx<ty){x+=sx;tx+=stepX;}else{y+=sy;ty+=stepY;}
  append();
 }
 numberLast=cell;numberConnected=true;
}
void App::drawMark(ImDrawList*dl,const Mark&m,bool preview){if(m.points.empty())return;float alpha=markOpacity*(preview?.65f:1.f);ImU32 ink=faded(m.color,alpha);
 if(m.kind==Kind::Stroke&&std::any_of(m.points.begin(),m.points.end(),[](Point p){return p.inkScale!=1;})){
  for(size_t i=0;i<m.points.size();++i){
   auto p=m.points[i];
   if(i){
    auto prev=m.points[i-1];
    dl->AddLine(im(prev),im(p),ink,std::max(.6f,m.width*.5f*(prev.inkScale+p.inkScale)));
   }
   float r=m.width*.5f*p.inkScale;
   if(r>=1||m.points.size()==1)dl->AddCircleFilled(im(p),std::max(.5f,r),ink,12);
  }
  return;
 }
 if(m.kind==Kind::Stroke){if(m.points.size()==1)dl->AddCircleFilled(im(m.points[0]),m.width*.5f,ink);else{std::vector<ImVec2> points;for(auto&p:m.points)points.push_back(im(p));dl->AddPolyline(points.data(),int(points.size()),ink,0,m.width);}return;}
 if(m.kind==Kind::Arrow){Point a=m.points[0],b=m.points.back(),delta=b-a;float n=length(delta);if(n<1)return;Point d=delta*(1/n),normal{-d.y,d.x};float head=std::min(n*.45f,std::max(12.f*uiScale,m.width*4));dl->AddLine(im(a),im(b),ink,m.width);dl->AddTriangleFilled(im(b),im(b-d*head+normal*(head*.43f)),im(b-d*head-normal*(head*.43f)),ink);return;}
 Point c=m.points[0];float radius=m.radius;
 if(m.kind==Kind::Number){
  char label[24];std::snprintf(label,sizeof(label),"%d",m.number);float fs=radius*1.5f;
  auto font=numberFont?numberFont:ImGui::GetFont();auto size=font->CalcTextSizeA(fs,1e6,0,label);if(size.x>radius*1.8f){fs*=radius*1.8f/size.x;size=font->CalcTextSizeA(fs,1e6,0,label);}
  ImVec2 origin{c.x-size.x*.5f,c.y-size.y*.5f};float bold=std::max(.7f,radius*.04f),outline=std::max(1.5f,radius*.085f);
  // Stamp the full silhouette around the glyph, then a lightly expanded white fill.
  for(int i=0;i<16;i++){float a=i*6.2831853f/16;dl->AddText(font,fs,{origin.x+std::cos(a)*(outline+bold),origin.y+std::sin(a)*(outline+bold)},faded(IM_COL32(0,0,0,255),alpha),label);}
  for(int i=0;i<8;i++){float a=i*6.2831853f/8;dl->AddText(font,fs,{origin.x+std::cos(a)*bold,origin.y+std::sin(a)*bold},faded(IM_COL32(255,255,255,255),alpha),label);}
  dl->AddText(font,fs,origin,faded(IM_COL32(255,255,255,255),alpha),label);return;
 }
 ImVec2 verts[16],inner[16],shadow[16],softShadow[16];for(int i=0;i<16;i++){float a=-1.5707963f+i*3.14159265f/8,r=radius*(i%2?.57f:1.f),x=std::cos(a)*r,y=std::sin(a)*r;verts[i]={c.x+x,c.y+y};inner[i]={c.x+x*.84f,c.y+y*.84f};shadow[i]={c.x+x*1.04f+2.5f*uiScale,c.y+y*1.04f+4*uiScale};softShadow[i]={c.x+x*1.12f+3*uiScale,c.y+y*1.12f+6*uiScale};}
 dl->AddConcavePolyFilled(softShadow,16,faded(IM_COL32(0,0,0,255),alpha*.25f));
 dl->AddConcavePolyFilled(shadow,16,faded(IM_COL32(23,18,12,255),alpha*.8f));
 // Faceted antique-gold bevel: lit upper edges, deep bronze lower edges.
 for(int i=0;i<16;i++){int j=(i+1)%16;ImVec2 face[]={verts[i],verts[j],inner[j],inner[i]};float y=(verts[i].y+verts[j].y)*.5f-c.y;ImU32 shade=y<-radius*.1f?IM_COL32(232,202,132,255):y>radius*.1f?IM_COL32(126,89,40,255):IM_COL32(181,143,73,255);dl->AddConvexPolyFilled(face,4,faded(shade,alpha));}
 dl->AddConcavePolyFilled(inner,16,ink);
 dl->AddPolyline(verts,16,faded(IM_COL32(76,61,39,255),alpha),ImDrawFlags_Closed,4*uiScale);
 dl->AddPolyline(verts,16,faded(IM_COL32(224,192,114,255),alpha),ImDrawFlags_Closed,1.7f*uiScale);
 dl->AddPolyline(inner,16,faded(IM_COL32(255,232,158,255),alpha*.65f),ImDrawFlags_Closed,.8f*uiScale);
}
void App::drawGrid(ImDrawList* dl,float w,float h,const Grid* preview){
 const Grid& grid=preview?*preview:terrainBase?terrainBase->grid:this->grid;int x0,x1,y0,y1;if(!grid.visibleCells(w,h,x0,x1,y0,y1))return;
 auto finite=[](Point p){return std::isfinite(p.x)&&std::isfinite(p.y)&&std::abs(p.x)<1e7f&&std::abs(p.y)<1e7f;};
 dl->PushClipRect({0,0},{w,h},true);
 if(!preview&&tint&&gridConfirmed&&!levelPaused)for(int y=y0;y<y1;++y)for(int x=x0;x<x1;++x){
  if(grid.denominator(x-.5f,y-.5f)<=.02f||grid.denominator(x+.5f,y+.5f)<=.02f)continue;
  Point p[]={grid.at(x-.5f,y-.5f),grid.at(x+.5f,y-.5f),grid.at(x+.5f,y+.5f),grid.at(x-.5f,y+.5f)};
  if(!std::all_of(p,p+4,finite))continue;ImVec2 q[]={im(p[0]),im(p[1]),im(p[2]),im(p[3])};
  dl->AddConvexPolyFilled(q,4,faded(monochromeTint?(((x+y)&1)?IM_COL32(15,15,15,255):IM_COL32(245,245,245,255)):(((x+y)&1)?IM_COL32(29,48,79,255):IM_COL32(241,206,125,255)),tintOpacity));
 }
 if(editing&&gridEnabled&&(!terrainActive||preview)){
  ImU32 color=IM_COL32(234,213,143,90);auto line=[&](Point a,Point b){if(finite(a)&&finite(b))dl->AddLine(im(a),im(b),color,1);};
  for(int x=x0;x<=x1;++x)line(grid.at(x-.5f,float(y0)-.5f),grid.at(x-.5f,float(y1)+.5f));
  for(int y=y0;y<=y1;++y)line(grid.at(float(x0)-.5f,y-.5f),grid.at(float(x1)+.5f,y-.5f));
  if(x1-x0<90&&y1-y0<90)for(int y=y0;y<=y1;++y)for(int x=x0;x<=x1;++x){auto p=grid.at(float(x),float(y));if(finite(p))dl->AddCircleFilled(im(p),1.5f*uiScale,IM_COL32(255,232,155,140),6);}
 }
 dl->PopClipRect();
}
void App::panel(){float s=uiScale;ImGui::SetNextWindowPos({18*s,22*s},ImGuiCond_FirstUseEver);ImGui::SetNextWindowSize({326*s,0},ImGuiCond_Always);ImGui::SetNextWindowSizeConstraints({326*s,0},{326*s,std::max(1.f,ImGui::GetIO().DisplaySize.y-36*s)});
 ImGui::PushStyleVar(ImGuiStyleVar_WindowPadding,{17*s,14*s});ImGui::PushStyleVar(ImGuiStyleVar_ItemSpacing,{7*s,5*s});
 ImGui::Begin("##StarSketch",nullptr,ImGuiWindowFlags_NoTitleBar|ImGuiWindowFlags_NoResize|ImGuiWindowFlags_NoCollapse|ImGuiWindowFlags_NoSavedSettings|ImGuiWindowFlags_AlwaysAutoResize);
 auto dl=ImGui::GetWindowDrawList();ImVec2 wp=ImGui::GetWindowPos(),ws=ImGui::GetWindowSize();panelMin=pt(wp);panelMax={wp.x+ws.x,wp.y+ws.y};dl->AddRect({wp.x+4*s,wp.y+4*s},{wp.x+ws.x-4*s,wp.y+ws.y-4*s},IM_COL32(173,140,74,100),5*s);
 auto notice=updateNotice(availableUpdate);if(!notice.empty()){
  ImGui::PushTextWrapPos(0);ImGui::TextColored(ImVec4(.43f,.89f,.56f,1),"%s",notice.c_str());ImGui::PopTextWrapPos();ImGui::Separator();
 }
 ImGui::TextColored(ImVec4(.94f,.80f,.48f,1),"沉星草稿");ImGui::SameLine();ImGui::TextDisabled("  屏幕标注 · %s",CurrentVersion);ImGui::Separator();
 if(gameBuildWarning!=ErrorId::None){
  ImGui::PushTextWrapPos(0);ImGui::TextColored(ImVec4(.60f,.60f,.60f,1),"%s",errorMessage(gameBuildWarning).c_str());ImGui::PopTextWrapPos();
 }
 ImGui::BeginDisabled(settingsOpen||reportOpen);
 if(coop){
  if(ImGui::Button("收起工具栏",{133*s,30*s})){coopPanel=false;toolbarUntil=ImGui::GetTime()+3;}
  ImGui::SameLine();
  if(ImGui::Button("切回单人",{133*s,30*s}))setCoop(false);
  if(row("laser",freeKey(ImGuiKey_L)?"L":"-","激光笔",coopLaser)){cancelGesture();tool=Kind::Stroke;coopLaser=true;}
 }else if(ImGui::Button(freeKey(ImGuiKey_F8)?"双人协作    F8":"双人协作",{0,29*s}))setCoop(true);
 if(row("map",freeKey(ImGuiKey_F7)?"F7":"-",mapEnabled?"地图标记":"屏幕标记",mapEnabled))toggleMap();
 if(mapEnabled)terrainPanel();
 if(row("pen",bindings.label(Action::Pen).c_str(),"自由画笔",tool==Kind::Stroke&&!coopLaser)){coopLaser=false;cancelGesture();padEraseTool=false;tool=Kind::Stroke;}
 if(row("arrow",bindings.label(Action::Arrow).c_str(),"箭头",tool==Kind::Arrow)){coopLaser=false;cancelGesture();padEraseTool=false;tool=Kind::Arrow;}
 if(row("pin",bindings.label(Action::Pin).c_str(),"星标",tool==Kind::Pin)){coopLaser=false;cancelGesture();padEraseTool=false;tool=Kind::Pin;}
 if(row("number",bindings.label(Action::Number).c_str(),"编号",tool==Kind::Number)){coopLaser=false;cancelGesture();padEraseTool=false;tool=Kind::Number;}
 if(tool==Kind::Number){ImGui::TextDisabled("下个编号：%d",document.nextNumber);ImGui::TextWrapped("开启吸附后，按住左键滑动快速编号");}
 if(row("restartNumber",bindings.label(Action::RestartNumber).c_str(),"编号从 1 开始"))restartNumbers();
 row("eraser",bindings.label(Action::Erase).c_str(),"按住擦除");
 if(row("grid",bindings.label(Action::Grid).c_str(),"网格与吸附",gridEnabled)){gridEnabled=!gridEnabled;if(gridEnabled&&!gridConfirmed&&!gridRecoveryActive&&!gridDirectionPending&&!cameraPickerOpen&&!levelPaused)requestGrid();}
 if(row("tint",bindings.label(Action::Tint).c_str(),"棋盘染色",tint)){tint=!tint;if(tint&&!gridConfirmed&&!gridRecoveryActive&&!gridDirectionPending&&!cameraPickerOpen&&!levelPaused)requestGrid();}
 if(row("cameraPicker",bindings.label(Action::Calibrate).c_str(),"临时选择相机",cameraPickerOpen))startCameraPicker();
 if(ImGui::Button("重新识别",{137*s,29*s}))requestImmediateGrid();ImGui::SameLine();if(ImGui::Button(((coop?"隐藏面板  ":"退出绘画  ")+bindings.label(Action::Toggle)).c_str(),{137*s,29*s})){
  if(coop){coopPanel=false;coopHidden=true;}else wantExit=true;
 }
 if(gridEnabled&&grid.usable()&&!gridConfirmed&&!gridDirectionPending&&!cameraPickerOpen&&!levelPaused){if(ImGui::Button("采用候选网格",{0,29*s})){gridRefresh.cancel();gridConfirmed=true;status="已采用候选网格，可继续精调";}}
 gridTuningPanel();
 ImGui::Spacing();ImGui::Separator();
 ImGui::TextDisabled("画笔 / 箭头 / 星标共用颜色");
 for(int i=0;i<5;i++){ImGui::PushID(i);ImVec4 c=ImGui::ColorConvertU32ToFloat4(colors[i]);if(ImGui::ColorButton("##color",c,ImGuiColorEditFlags_NoTooltip,{37*s,24*s}))colorIndex=i;if(colorIndex==i){auto a=ImGui::GetItemRectMin(),b=ImGui::GetItemRectMax();dl->AddRect(a,b,Pale,2,0,2);}if(ImGui::IsItemHovered())ImGui::SetTooltip("%s",i<3?(i==0?"红色":i==1?"白色":"蓝色"):"自定义颜色：在键位与设置中编辑");ImGui::PopID();if(i<4)ImGui::SameLine();}

 ImGui::Separator();if(ImGui::Button("键位与设置",{0,29*s})){finishGesture();cancelGesture();settingsOpen=true;capturingBinding=-1;bindingStatus.clear();}
 ImGui::TextWrapped("%s 清空 · %s 撤销 · %s 重做",bindings.label(Action::Clear).c_str(),bindings.label(Action::Undo).c_str(),bindings.label(Action::Redo).c_str());ImGui::TextDisabled("Esc 取消 / 返回游戏");if(!status.empty()){ImGui::PushTextWrapPos(0);ImGui::TextColored(ImVec4(.76f,.80f,.78f,1),"%s",status.c_str());ImGui::PopTextWrapPos();}
 reportButton();ImGui::EndDisabled();
 ImGui::End();ImGui::PopStyleVar(2);
}
void App::gridTuningPanel(){float s=uiScale;
 if(gridEnabled&&!cameraPickerOpen){if(gridDirectionPending)ImGui::SetNextItemOpen(true,ImGuiCond_Always);
 if(ImGui::CollapsingHeader("网格精调")){ImGui::PushItemWidth(145*s);
 if(gridRecoveryActive&&recoveryOption){ImGui::BeginDisabled(levelPaused);int aspect=recoveryAspect,fit=recoveryFit;if(cameraMappingControls(*recoveryOption,aspect,fit,true))updateRecoveryMapping(aspect,fit);ImGui::TextWrapped("切换游戏画面比例或显示方式会重置下方精调；请先选择显示方式，再调整格距等参数。");ImGui::EndDisabled();}
 if(gridFromGame&&grid.usable()){
  ImGui::TextWrapped(gridDirectionPending?"请调整方向并确认；确认前仅显示预览":"方向选择会自动保存，仅影响网格");
  bool horizontal=(gridDirection&1)!=0,vertical=(gridDirection&2)!=0;
  bool directionChanged=ImGui::Checkbox("左右翻转",&horizontal);ImGui::SameLine();directionChanged=ImGui::Checkbox("上下翻转",&vertical)||directionChanged;
  if(directionChanged)adjustGridDirection((horizontal?1:0)|(vertical?2:0));
  if(ImGui::Button("恢复原始方向"))adjustGridDirection(0);
  if(gridDirectionPending){ImGui::SameLine();if(ImGui::Button("确认并记住"))confirmGridDirection();}
 }
 ImGui::BeginDisabled(!grid.usable()||gridDirectionPending||cameraPickerOpen||levelPaused);
 if(gridFromGame){if(ImGui::DragFloat("高度层",&gridPlaneZ,.05f,-1000,1000,"%.2f")){gridPlaneOverride=true;requestGrid();}if(ImGui::Button("使用角色所在层")){gridPlaneOverride=false;requestGrid();}}
 bool changed=ImGui::DragFloat2("基点",&grid.origin.x,.5f,0,0,"%.1f");changed=ImGui::DragFloat2("横向步长",&grid.u.x,.2f,0,0,"%.1f")||changed;changed=ImGui::DragFloat2("纵向步长",&grid.v.x,.2f,0,0,"%.1f")||changed;if(std::abs(grid.px)+std::abs(grid.py)>.00001f)changed=ImGui::DragFloat2("透视参数",&grid.px,.00001f,-.2f,.2f,"%.5f")||changed;if(changed){mapScene=false;gridFromGame=false;gridRefresh.cancel();gridConfirmed=grid.usable();}
 ImGui::PopItemWidth();if(ImGui::Button("格距 ×2")){grid.scaleStep(2);mapScene=false;gridFromGame=false;gridRefresh.cancel();gridConfirmed=grid.usable();}ImGui::SameLine();if(ImGui::Button("格距 ÷2")){if(length(grid.u)>16&&length(grid.v)>16){grid.scaleStep(.5f);mapScene=false;gridFromGame=false;gridRefresh.cancel();gridConfirmed=grid.usable();}}ImGui::EndDisabled();}}
}
void App::cameraPickerPanel(float w,float h){
 if(!cameraPickerOpen)return;float s=uiScale,width=std::max(1.f,std::min(354*s,w-16*s));
 if(pickerPlaceFrames>0){ImGui::SetNextWindowPos({std::clamp(panelMax.x+8*s,8*s,std::max(8*s,w-width-8*s)),std::clamp(panelMin.y,8*s,std::max(8*s,h-400*s))},ImGuiCond_Always);--pickerPlaceFrames;}
 ImGui::SetNextWindowSize({width,0},ImGuiCond_Always);ImGui::SetNextWindowSizeConstraints({width,0},{width,std::max(1.f,h-16*s)});
 bool open=true,originalRequested=false;
 if(ImGui::Begin("临时选择相机",&open,ImGuiWindowFlags_NoSavedSettings|ImGuiWindowFlags_NoResize|ImGuiWindowFlags_NoCollapse|ImGuiWindowFlags_AlwaysAutoResize)){
  ImGui::BeginDisabled(reportOpen);
  ImGui::TextWrapped("切换候选预览网格，可翻转或调整高度；贴合后本次采用，不保存相机身份。");
  if(pickerCollecting)ImGui::TextUnformatted("正在采集，请保持当前视角...");
  else if(cameraOptions.empty())ImGui::TextWrapped("没有可用候选，请返回普通游戏视角后刷新候选。");
  else ImGui::Text("候选 %d / %zu",selectedCamera+1,cameraOptions.size());
  ImGui::BeginDisabled(pickerCollecting||settingsOpen||reportOpen);
  if(!cameraOptions.empty()){
   if(ImGui::BeginChild("##cameraChoices",{0,132*s},ImGuiChildFlags_Borders|(padPointer?ImGuiChildFlags_NavFlattened:0))){
    for(size_t i=0;i<cameraOptions.size();++i){char label[100];std::snprintf(label,sizeof(label),"候选 %zu%s",i+1,cameraOptions[i].scenePose?"（场景相机·试用）":auxiliaryCamera(cameraOptions[i].camera.sourceType())?"（辅助视图）":cameraOptions[i].projectionUnverified?"（待确认）":cameraOptions[i].directionCategory?"（方向异常）":"（原方案）");
     if(ImGui::Selectable(label,selectedCamera==int(i)))selectCamera(int(i));
    }
   }ImGui::EndChild();
   if(auto option=selectedCameraOption();option&&option->scenePose)ImGui::TextWrapped("场景相机为试用来源，请在普通游戏视角检查网格贴合后采用；地图或过场画面请返回后刷新候选。");
   if(auto option=selectedCameraOption();option&&auxiliaryCamera(option->camera.sourceType()))ImGui::TextWrapped("辅助视图可能与画面不一致，请检查翻转和高度后再采用。");
   if(auto option=selectedCameraOption();option&&option->projectionUnverified)ImGui::TextWrapped("此候选未通过完整自动校验，请检查网格贴合后再采用。");
   if(ImGui::Button("上一项"))selectCamera((selectedCamera+int(cameraOptions.size())-1)%int(cameraOptions.size()));
   ImGui::SameLine();if(ImGui::Button("下一项"))selectCamera((selectedCamera+1)%int(cameraOptions.size()));
   if(auto option=selectedCameraOption()){ImGui::PushItemWidth(150*s);cameraMappingControls(*option,pickerAspect,pickerFit);ImGui::PopItemWidth();}
   bool horizontal=(pickerFlip&1)!=0,vertical=(pickerFlip&2)!=0;
   ImGui::Checkbox("左右翻转",&horizontal);ImGui::SameLine();ImGui::Checkbox("上下翻转",&vertical);pickerFlip=(horizontal?1:0)|(vertical?2:0);
   ImGui::Checkbox("指定高度层",&pickerHeightOverride);
   if(pickerHeightOverride){ImGui::SetNextItemWidth(150*s);ImGui::DragFloat("高度",&pickerZ,.05f,-1000,1000,"%.2f");}
   else if(auto option=selectedCameraOption())ImGui::Text("%s：%.2f",option->actorLayer?"角色高度层":"默认高度（请检查）",option->suggestedZ);
  }
  ImGui::EndDisabled();
  ImGui::BeginDisabled(pickerCollecting||settingsOpen||reportOpen||!cameraPickerPreview().usable());
  bool apply=ImGui::Button("本次采用");ImGui::EndDisabled();
  ImGui::SameLine();if(ImGui::Button("刷新候选"))startCameraPicker();
  ImGui::SameLine();if(ImGui::Button("取消"))open=false;
  ImGui::BeginDisabled(pickerCollecting||settingsOpen||reportOpen);
  if(ImGui::Button("使用原方案"))originalRequested=true;
  ImGui::EndDisabled();
  if(!status.empty())ImGui::TextWrapped("%s",status.c_str());
  ImGui::BeginDisabled(settingsOpen||reportOpen);reportButton();ImGui::EndDisabled();
  if(apply)adoptCameraPreview();
  ImGui::EndDisabled();
 }
 ImGui::End();if(originalRequested)requestOriginalGrid();else if(!open)cancelCameraPicker();
}
void App::terrainPanel(){
 if(ImGui::Checkbox("多层地形吸附",&terrainEnabled)){
  finishGesture();cancelGesture();inputSuppressed=true;
  if(terrainEnabled)gridEnabled=true;
 }
 if(!terrainEnabled)return;
 if(!gridEnabled){ImGui::TextDisabled("请开启网格");return;}
 if(!mapScene||!gridConfirmed){ImGui::TextDisabled("请选择场景相机");return;}
 if(!terrain||terrainLevel!=levelWatch.current){ImGui::TextDisabled("正在读取地形");return;}
 if(terrain->floors.empty()){ImGui::TextDisabled("无静态地面，沿用当前平面");return;}
 std::string label=lockHeight?"Z "+std::to_string(*lockHeight):"自动";
 if(ImGui::BeginCombo("高度",label.c_str())){
  if(ImGui::Selectable("自动",!lockHeight))lockHeight.reset();
  for(int z:terrain->heights)
   if(ImGui::Selectable(("Z "+std::to_string(z)).c_str(),lockHeight==z))lockHeight=z;
  ImGui::EndCombo();
 }
}
static void drawTiles(ImDrawList* dl,const std::vector<Terrain::Tile>& tiles,
                      const std::optional<Terrain::Tile>& hit,Point pointer,float scale){
 for(const auto& tile:tiles){
  auto xy=tile.xy;
  bool selected=hit&&tile.plane==hit->plane&&xy.x==hit->xy.x&&xy.y==hit->xy.y;
  ImVec2 corners[4];int n=0;
  for(Point d:{Point{-.48f,-.48f},Point{.48f,-.48f},Point{.48f,.48f},Point{-.48f,.48f}}){
   Point p=tile.plane->grid.project(xy+d);
   if(!(std::abs(p.x)<1e6f&&std::abs(p.y)<1e6f))break;
   corners[n++]=im(p);
  }
  if(n!=4)continue;
  auto color=selected?IM_COL32(255,224,120,255):IM_COL32(82,222,221,165);
  dl->AddPolyline(corners,4,color,ImDrawFlags_Closed,(selected?2.7f:1.3f)*scale);
  dl->AddCircleFilled(im(tile.center),(selected?4.f:2.f)*scale,color);
 }
 if(hit){
  char label[32];std::snprintf(label,sizeof(label),"Z %.0f",hit->plane->z);
  auto a=im(pointer+Point{16,-32}*scale);auto size=ImGui::CalcTextSize(label);
  dl->AddRectFilled({a.x-4,a.y-2},{a.x+size.x+4,a.y+size.y+2},IM_COL32(13,25,37,210),4);
  dl->AddText(a,Pale,label);
 }
}
void App::toggleMap(){
 resetPadGesture();releaseLaser();document.target.reset();
 mapEnabled=!mapEnabled;inputSuppressed=true;
}
bool App::wantsMapPose()const{
 if(!mapScene||!gridPinned||!gridConfirmed||cameraPickerOpen||gridDirectionPending||levelPaused||
    !levelWatch.known||!levelWatch.available||levelWatch.transitioning())return false;
 return mapEnabled||std::any_of(document.marks.begin(),document.marks.end(),[](const Mark& m){return bool(m.plane);});
}
Grid App::mapGrid(float w,float h,float z)const{
 if(!mapPose)return {};
 CameraOption camera{};camera.scenePose=true;camera.pose=*mapPose;
 return cameraOptionGrid(camera,w,h,z,mapFlip,mapAspect,CameraFit(mapFit));
}
void App::mapCanvas(float w,float h){
 bool live=mapPose.has_value()&&wantsMapPose();
 std::map<float,PlaneRef> views;
 auto view=[&](float z)->PlaneRef{
  if(!live||!std::isfinite(z))return {};
  auto& result=views[z];
  if(!result){
   auto projected=mapGrid(w,h,z);
   if(projected.usable())result=std::make_shared<MapPlane>(MapPlane{projected,levelWatch.current,z});
  }
  return result;
 };
 document.target=mapEnabled?view(mapZ):nullptr;
 terrainGap=false;
 terrainActive=editing&&document.target&&gridEnabled&&terrainEnabled&&terrain&&
               terrainLevel==levelWatch.current&&!terrain->floors.empty();
 terrainBase=terrainActive?document.target:nullptr;
 if(terrainActive){
  Point p=padPointer?padCursor:pt(ImGui::GetIO().MousePos);
  if(p.x>=0&&p.y>=0&&p.x<w&&p.y<h&&!settingsOpen&&!reportOpen&&!coopLaser&&
     !ImGui::IsWindowHovered(ImGuiHoveredFlags_AnyWindow)){
   std::vector<Terrain::Tile> tiles;
   auto hit=terrain->nearby(p,lockHeight,view,tiles);
   drawTiles(ImGui::GetBackgroundDrawList(),tiles,hit,p,uiScale);
   if(hit)document.target=hit->plane;
   else terrainGap=true;
  }else terrainGap=true;
 }
 auto project=[&](Mark& mark){
  return mark.plane&&mark.project(view(mark.plane->z),mark.tipPlane?view(mark.tipPlane->z):nullptr);
 };
 for(auto& m:document.marks)if(m.plane){
  if(m.plane->level==levelWatch.current)project(m);
  else m.hidden=true;
 }
 // A freehand stroke stays on its starting plane through the whole gesture.
 if(drawing&&current.kind==Kind::Stroke&&current.plane&&document.target)
  document.target=view(current.plane->z);
 mapPose.reset();
 if(!mapEnabled){canvas(w,h);return;}
 if(!document.target||(drawing&&!project(current))){
  finishGesture();cancelGesture();
  if(editing&&!cameraPickerOpen&&!document.target)
   ImGui::GetForegroundDrawList()->AddText({20*uiScale,16*uiScale},Gold,"地图标记暂停，请选择场景相机或切回屏幕");
 }
 // Keep the adopted snapshot untouched for screen mode and the picker.
 Grid saved=grid;
 grid=document.target?document.target->grid:Grid{};
 canvas(w,h);
 if(drawing&&!current.capture(document.target))cancelGesture();
 grid=saved;
}
void App::canvas(float w,float h){auto dl=ImGui::GetBackgroundDrawList();if(cameraPickerOpen){auto preview=cameraPickerPreview();drawGrid(dl,w,h,&preview);}else drawGrid(dl,w,h);for(auto&m:document.marks)if(!m.hidden)drawMark(dl,m);
 if(coop){if(!ImGui::GetIO().MouseDown[0])releaseLaser();laserOverlay(dl);}
 if(editing&&padPointer&&padInput.connected){if(!mapEnabled||document.target)padCanvas(w,h);return;}
 if(!editing||settingsOpen||reportOpen||padQuick||inputSuppressed)return;auto&io=ImGui::GetIO();Point mouse=pt(io.MousePos);
 // ImGui drops HoveredWindow during a drag that began on the external canvas.
 bool overPanel=mouse.x>=panelMin.x&&mouse.y>=panelMin.y&&mouse.x<panelMax.x&&mouse.y<panelMax.y;
 bool overUI=overPanel||ImGui::IsWindowHovered(ImGuiHoveredFlags_AnyWindow)||ImGui::IsAnyItemActive();bool inside=mouse.x>=0&&mouse.y>=0&&mouse.x<w&&mouse.y<h;bool eraseHeld=bindings.active(Action::Erase,true)||(padLayout&&padEraseTool&&io.MouseDown[0]);
 if(coop&&inside&&!overUI&&!cameraPickerOpen&&!eraseHeld){
  // A high contrast ring stays visible even if the game hides its OS cursor.
  auto fg=ImGui::GetForegroundDrawList();
  io.MouseDrawCursor=false;
  if(!coopLaser){
   fg->AddCircle(im(mouse),7.5f*uiScale,IM_COL32(14,18,27,245),24,3.8f*uiScale);
   fg->AddCircle(im(mouse),7.5f*uiScale,IM_COL32(255,251,210,255),24,1.7f*uiScale);
   fg->AddCircleFilled(im(mouse),2.4f*uiScale,selectedColor(),12);
  }
 }
 if(erasing&&!eraseHeld)finishGesture();
 if(coop&&laserInput(mouse,inside&&!overUI&&!cameraPickerOpen,eraseHeld))return;
 if(mapEnabled&&!document.target)return;
 bool snapNumbers=tool==Kind::Number&&snappingReady();
 if(numbering&&(!io.MouseDown[0]||eraseHeld||!snapNumbers))finishGesture();
 if(numbering){if(inside&&!overUI)numberCells(grid.cell(mouse));else numberConnected=false;}
 if(cameraPickerOpen)return;
 if(inside&&!overUI&&eraseHeld){cancelGesture();if(!erasing){eraseBefore=document.snapshot();eraseLast=mouse;erasing=true;eraseChanged=false;}eraseChanged=document.eraseSweep(eraseLast,mouse,eraseRadius*uiScale)||eraseChanged;eraseLast=mouse;}
 if(terrainGap&&tool==Kind::Arrow&&ImGui::IsMouseReleased(0))cancelGesture();
 if(inside&&!overUI&&!eraseHeld&&(!terrainGap||tool==Kind::Stroke)){
  Point point=(tool!=Kind::Stroke&&snappingReady())?grid.snap(mouse):mouse;
  const bool pen=tool==Kind::Stroke&&io.MouseSource==ImGuiMouseSource_Pen;
  const float scale=pen&&pressureEnabled&&penPressure>0&&penPressure<=1
      ?.3f+1.4f*std::sqrt(penPressure):1.f;
  if(ImGui::IsMouseClicked(0)){
   penStroke=pen;lastRawPen=point;point.inkScale=scale;
   current={};current.kind=tool;current.width=penWidth*uiScale;current.color=selectedColor();current.radius=(tool==Kind::Number?numberRadius:pinRadius)*uiScale;current.points={point};if(snapNumbers){numberBefore=document.snapshot();numbering=true;numberChanged=false;numberConnected=false;numberedCells.clear();numberCells(grid.cell(mouse));current.points.clear();}else if(tool==Kind::Pin||tool==Kind::Number){document.add(current);current.points.clear();}else{drawing=true;if(tool==Kind::Arrow)current.points.push_back(point);}}
  if(drawing&&io.MouseDown[0]&&penStroke&&pen){
   // A stationary tip must not generate more samples as the filter converges.
   if(distance(lastRawPen,point)>.7f*uiScale){
    Point last=current.points.back();
    float step=distance(lastRawPen,point)/uiScale;
    lastRawPen=point;
    if(smoothEnabled&&smoothing>0){
     float speed=step/std::max(.001f,io.DeltaTime);
     float weight=1-smoothing/(1+speed/720.f);
     point=last+(point-last)*weight;
    }
    point.inkScale=scale;
    current.points.push_back(point);
   }
  }else
  if(drawing&&io.MouseDown[0]){if(tool==Kind::Stroke){if(distance(current.points.back(),point)>.7f*uiScale)current.points.push_back(point);}else current.points.back()=point;}
  if(!drawing&&(tool==Kind::Pin||tool==Kind::Number)){Mark preview;preview.kind=tool;preview.color=selectedColor();preview.points={point};preview.radius=(tool==Kind::Number?numberRadius:pinRadius)*uiScale;preview.number=tool==Kind::Number?document.nextNumber:0;bool occupied=false;for(const auto&mark:document.marks)if(!mark.hidden&&mark.kind==tool&&!mark.points.empty()&&distance(mark.points[0],point)<std::max(mark.radius,preview.radius)){occupied=true;break;}if(!occupied)drawMark(ImGui::GetForegroundDrawList(),preview,true);}
 }
 if(drawing&&ImGui::IsMouseReleased(0)){
  if(penStroke&&current.kind==Kind::Stroke&&smoothEnabled&&!current.points.empty()){
   // Finish at the last in-contact position, not a hover or a cancelled pointer.
   auto&end=current.points.back();end.x=lastRawPen.x;end.y=lastRawPen.y;
  }
  if(current.kind==Kind::Stroke||distance(current.points.front(),current.points.back())>3*uiScale)document.add(current);cancelGesture();}
 if(drawing)drawMark(dl,current,true);
 if(inside&&!overUI&&eraseHeld){auto fg=ImGui::GetForegroundDrawList();fg->AddCircle(im(mouse),eraseRadius*uiScale,IM_COL32(250,224,165,220),48,1.5f);fg->AddCircleFilled(im(mouse),2*uiScale,Gold);}
}
void App::settingsPanel(){
 if(!settingsOpen)return;float s=uiScale;
 ImGui::SetNextWindowPos({ImGui::GetIO().DisplaySize.x*.5f,ImGui::GetIO().DisplaySize.y*.5f},ImGuiCond_Appearing,{.5f,.5f});
 ImGui::SetNextWindowSize({600*s,std::max(1.f,std::min(720*s,ImGui::GetIO().DisplaySize.y-40*s))},ImGuiCond_Always);
 ImGui::PushStyleColor(ImGuiCol_TitleBg,{.035f,.055f,.085f,1});ImGui::PushStyleColor(ImGuiCol_TitleBgActive,{.12f,.14f,.16f,1});
 if(ImGui::Begin("键位与设置",&settingsOpen,ImGuiWindowFlags_NoSavedSettings|ImGuiWindowFlags_NoResize|ImGuiWindowFlags_NoCollapse)){
  ImGui::BeginChild("##settingsBody",{0,-38*s},padPointer?ImGuiChildFlags_NavFlattened:ImGuiChildFlags_None);
  ImGui::Combo("界面模式",&padUiMode,"自动（按打开方式）\0固定键鼠\0固定手柄\0");
  padicons::entry(padEntryEnabled,s);padBindingsPanel();ImGui::TextWrapped("双扳机在 180ms 内一起压下打开；单独扳机增加约 180ms 等待。界面模式在下次打开时生效。");
  ImGui::Checkbox("切换关卡自动清除标注",&autoClearOnLevel);
  ImGui::TextWrapped("初始默认关闭，会记住你的选择。开启后，确认切换关卡再清除标注并将编号归 1；可撤销。加载中或读取未确认时保留标注。");
  ImGui::TextDisabled("关卡监测：%s",levelWatch.known&&levelWatch.available&&!levelWatch.transitioning()?"已就绪":"等待可信数据");
  ImGui::TextWrapped("%s",preferencesStatus.c_str());
  ImGui::Separator();
  if(ImGui::CollapsingHeader("数位笔压感与平滑")){
   ImGui::Checkbox("压感笔宽",&pressureEnabled);
   ImGui::SameLine();ImGui::Checkbox("轨迹平滑",&smoothEnabled);
   ImGui::BeginDisabled(!smoothEnabled);
   ImGui::SetNextItemWidth(200*s);ImGui::SliderFloat("平滑强度",&smoothing,0.f,.85f,"%.2f",ImGuiSliderFlags_AlwaysClamp);
   ImGui::EndDisabled();
   ImGui::TextDisabled("无压力时使用固定笔宽");
  }
  if(ImGui::CollapsingHeader("画笔、标记与颜色")){
 ImGui::SetNextItemWidth(155*s);ImGui::SliderFloat("笔触",&penWidth,1,12,"%.1f");ImGui::SetNextItemWidth(155*s);ImGui::SliderFloat("橡皮",&eraseRadius,5,60,"%.0f");ImGui::SetNextItemWidth(155*s);ImGui::SliderFloat("星标大小",&pinRadius,16,48,"%.0f");ImGui::SetNextItemWidth(155*s);ImGui::SliderFloat("编号大小",&numberRadius,16,48,"%.0f");ImGui::SetNextItemWidth(155*s);ImGui::SliderFloat("标记透明度",&markOpacity,.2f,.95f,"%.2f");ImGui::SetNextItemWidth(155*s);ImGui::SliderFloat("染色透明度",&tintOpacity,.04f,.5f,"%.2f");

   for(int i=3;i<5;++i){ImGui::PushID(i);auto c=ImGui::ColorConvertU32ToFloat4(colors[i]);float rgb[]={c.x,c.y,c.z};ImGui::SetNextItemWidth(200*s);if(ImGui::ColorEdit3(i==3?"自定义颜色 1":"自定义颜色 2",rgb,ImGuiColorEditFlags_NoAlpha|ImGuiColorEditFlags_NoSidePreview))colors[i]=ImGui::ColorConvertFloat4ToU32({rgb[0],rgb[1],rgb[2],1});ImGui::PopID();}
  }
  if(ImGui::CollapsingHeader("快捷键",ImGuiTreeNodeFlags_DefaultOpen)){
  ImGui::TextWrapped("点击按键后输入新组合；支持两个普通键同时按住，如 N+C，单键松开确认。也可搭配 Ctrl / Alt / Shift。Esc 取消录入或关闭窗口。");
  ImGui::TextWrapped("擦除也可使用右键或中键。设置和键位会永久保存，草稿不会保存。");ImGui::Separator();
  for(int i=0;i<int(Action::Count);++i){auto action=static_cast<Action>(i);ImGui::PushID(i);
   if(ImGui::Button(capturingBinding==i?(captureKey==ImGuiKey_None?"请按新组合...":"松开确认 / 加按第二键"):bindings.label(action).c_str(),{230*s,29*s})){capturingBinding=i;captureKey=ImGuiKey_None;captureAfterFrame=ImGui::GetFrameCount();bindingStatus.clear();}
   ImGui::SameLine();ImGui::TextUnformatted(ActionLabels[i]);ImGui::PopID();
  }
  }else{capturingBinding=-1;captureKey=ImGuiKey_None;}
  ImGui::Separator();if(!bindingStatus.empty())ImGui::TextWrapped("%s",bindingStatus.c_str());
  ImGui::EndChild();
  if(ImGui::Button("恢复默认键位")){bindings.reset();capturingBinding=-1;captureKey=ImGuiKey_None;bindingStatus="已恢复默认键位";inputSuppressed=true;}
  ImGui::SameLine();if(ImGui::Button("完成")){settingsOpen=false;capturingBinding=-1;inputSuppressed=true;}
 }
 ImGui::End();ImGui::PopStyleColor(2);if(!settingsOpen){capturingBinding=-1;inputSuppressed=true;}
}
void App::shortcuts(){
 if(padWheel){if(ImGui::IsKeyPressed(ImGuiKey_Escape,false))resetPadGesture();return;}
 auto&io=ImGui::GetIO();
 if(reportOpen){
  if(ImGui::IsKeyPressed(ImGuiKey_Escape,false)){reportOpen=false;inputSuppressed=true;}
  else if(bindings.active(Action::Calibrate))checkReportCamera();
  return;
 }
 if(settingsOpen){
  if(io.WantTextInput||ImGui::IsAnyItemActive()||ImGui::IsPopupOpen(nullptr,ImGuiPopupFlags_AnyPopupId)){capturingBinding=-1;captureKey=ImGuiKey_None;return;}
  if(ImGui::IsKeyPressed(ImGuiKey_Escape,false)){if(capturingBinding>=0){capturingBinding=-1;captureKey=ImGuiKey_None;bindingStatus="已取消改键";}else settingsOpen=false;inputSuppressed=true;return;}
  if(capturingBinding>=0&&ImGui::GetFrameCount()>captureAfterFrame){
   ImGuiKey pressed=ImGuiKey_None,secondPressed=ImGuiKey_None;for(auto key:KeyboardKeys)if(ImGui::IsKeyPressed(key.key,false)){if(pressed==ImGuiKey_None)pressed=key.key;else{secondPressed=key.key;break;}}
   auto action=static_cast<Action>(capturingBinding);
   if(action==Action::Erase){if(ImGui::IsMouseClicked(1))pressed=ImGuiKey_MouseRight;if(ImGui::IsMouseClicked(2))pressed=ImGuiKey_MouseMiddle;}
   KeyBinding binding{ImGuiKey_None};
   if(captureKey==ImGuiKey_None&&pressed!=ImGuiKey_None){captureKey=pressed;captureMods=io.KeyMods;if(secondPressed!=ImGuiKey_None)binding={secondPressed,io.KeyMods,captureKey};}
   else if(captureKey!=ImGuiKey_None&&pressed!=ImGuiKey_None&&pressed!=captureKey&&ImGui::IsKeyDown(captureKey))binding={pressed,io.KeyMods,captureKey};
   if(captureKey!=ImGuiKey_None&&ImGui::IsKeyReleased(captureKey))binding={captureKey,captureMods};
   if(binding.key!=ImGuiKey_None&&Bindings::supported(action,binding)){
    int conflict=bindings.conflict(action,binding);
    if(conflict>=0){inputError=ErrorId::KeyBindingConflict;bindingStatus=errorMessage(inputError)+"："+ActionLabels[conflict];}
    else{bindings.assign(action,binding);bindingStatus=std::string(ActionLabels[capturingBinding])+" 已改为 "+bindings.label(action);capturingBinding=-1;}
    captureKey=ImGuiKey_None;inputSuppressed=true;
   }
  }
  return;
 }
 const bool usingUi=editing&&(io.WantTextInput||ImGui::IsAnyItemActive()||ImGui::IsPopupOpen(nullptr,ImGuiPopupFlags_AnyPopupId));
 if(editing&&!usingUi&&io.KeyMods==0&&ImGui::IsKeyPressed(ImGuiKey_F7,false)&&freeKey(ImGuiKey_F7)){
  toggleMap();return;
 }
 if(!usingUi&&io.KeyMods==0&&ImGui::IsKeyPressed(ImGuiKey_F8,false)&&freeKey(ImGuiKey_F8)){
  setCoop(!coop);return;
 }
 if(!usingUi&&bindings.active(Action::Toggle)){
  if(coop&&editing){
   coopHidden=coopPanel||(!coopHidden&&ImGui::GetTime()<toolbarUntil);coopPanel=false;toolbarUntil=ImGui::GetTime()+4;
   finishGesture();cancelGesture();releaseLaser();
  }else{coopPaused=false;coopHidden=false;setEditing(!editing);}
  inputSuppressed=true;return;
 }
 if(inputSuppressed){bool held=io.MouseDown[0]||io.MouseDown[1]||io.MouseDown[2];for(auto key:KeyboardKeys)held=held||ImGui::IsKeyDown(key.key);if(!held&&io.KeyMods==0)inputSuppressed=false;return;}
 if(usingUi||!editing)return;
 if(coop&&io.KeyMods==0&&ImGui::IsKeyPressed(ImGuiKey_L,false)&&freeKey(ImGuiKey_L)){
  finishGesture();cancelGesture();releaseLaser();tool=Kind::Stroke;coopLaser=!coopLaser;
  return;
 }
 if(bindings.active(Action::RestartNumber)){restartNumbers();return;}
 for(auto choice:{std::pair<Action,Kind>{Action::Pen,Kind::Stroke},{Action::Arrow,Kind::Arrow},{Action::Pin,Kind::Pin},{Action::Number,Kind::Number}})if(bindings.active(choice.first)){finishGesture();cancelGesture();padEraseTool=false;releaseLaser();coopLaser=false;tool=choice.second;}
 if(bindings.active(Action::Grid)){gridEnabled=!gridEnabled;if(gridEnabled&&!gridConfirmed&&!gridRecoveryActive&&!gridDirectionPending&&!cameraPickerOpen&&!levelPaused)requestGrid();}
 if(bindings.active(Action::Tint)){tint=!tint;if(tint&&!gridConfirmed&&!gridRecoveryActive&&!gridDirectionPending&&!cameraPickerOpen&&!levelPaused)requestGrid();}
 if(bindings.active(Action::Calibrate)){releaseLaser();startCameraPicker();}
 if(bindings.active(Action::Clear)){trails.clear();if(padPointer)resetPadGesture();else{finishGesture();cancelGesture();}document.clear();}
 if(bindings.active(Action::Undo)){if(padPointer)resetPadGesture();else{finishGesture();cancelGesture();}document.undo();}
 if(bindings.active(Action::Redo)){if(padPointer)resetPadGesture();else{finishGesture();cancelGesture();}document.redo();}
 if(ImGui::IsKeyPressed(ImGuiKey_Escape,false)){if(cameraPickerOpen)cancelCameraPicker();else if(coop&&coopPanel){coopPanel=false;toolbarUntil=ImGui::GetTime()+3;}else if(drawing)cancelGesture();
  else if(coop){coopPaused=true;setEditing(false);}
  else wantExit=true;}
}
void App::frame(float w,float h){
 if(!std::isfinite(w)||!std::isfinite(h)||w<=0||h<=0){resetPadGesture();inputSuppressed=true;return;}
 resize(w,h);uiScale=std::clamp(h/1080.f,.75f,2.4f);ImGui::GetIO().FontGlobalScale=19.f/32.f*uiScale;
 bindings.update();shortcuts();padActions(w,h);
 if(editing){ImGui::BeginDisabled(padWheel);if(coop)coopBar(w,h);else if(padLayout)padPanel(w,h);else{panel();if(padQuick)padPanel(w,h);}cameraPickerPanel(w,h);settingsPanel();errorReportPanel(w,h);ImGui::EndDisabled();}
 else{
#ifdef STARSKETCH_LOADER_TRIAL
 constexpr auto hint="草稿纸 · ML";
#else
 constexpr auto hint="草稿纸";
#endif
 float s=uiScale;auto dl=ImGui::GetForegroundDrawList();auto label=bindings.label(Action::Toggle);float width=std::max(37.f*s,ImGui::CalcTextSize(label.c_str()).x+14*s);keycap(dl,{20*s,h-51*s},{20*s+width,h-18*s},label.c_str());if(!coop&&padEntryEnabled&&padInput.connected){padicons::draw(dl,{29*s+width,h-51*s},33*s,PadControl::LT);dl->AddText({64*s+width,h-43*s},IM_COL32(238,215,154,205),"+");padicons::draw(dl,{77*s+width,h-51*s},33*s,PadControl::RT);width+=92*s;}dl->AddText({31*s+width,h-43*s},IM_COL32(238,215,154,205),coop?"双人暂停 · 恢复绘图":hint);}
 mapCanvas(w,h);drawPadWheel(w,h);padRtPrevious=padRt;padPrevious=padInput.buttons;padHeldPrevious=padHeld;
}
}
