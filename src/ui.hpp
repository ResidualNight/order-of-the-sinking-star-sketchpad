#pragma once
#include "core.hpp"
#include "terrain.hpp"
#include "grid.hpp"
#include "grid_refresh.hpp"
#include "errors.hpp"
#include "bindings.hpp"
#include "level_watch.hpp"
#include "update_notice.hpp"
#include "camera_picker.hpp"
#include "feedback.hpp"
#include "imgui.h"
#include "pad_bindings.hpp"
#include <string>
#include <set>
#include <deque>
#include <optional>
#include <memory>
namespace sketch {
class App {
public:
 // Only coop is persistent. The presentation state and trails belong to this session.
 bool coop=false, coopPaused=false, coopPanel=false, coopHidden=false, coopLaser=false;
 bool coopBypassed=false;
 double toolbarUntil=0;
 struct Trail {std::vector<Point> points; double release=-1;};
 std::deque<Trail> trails;
 // Session-only. A sample is consumed by exactly one frame.
 bool mapEnabled=false,mapScene=false;
 float mapZ=0;int mapFlip=0,mapAspect=0,mapFit=0;
 std::optional<SceneCameraPose> mapPose;
 bool terrainEnabled=false,terrainActive=false,terrainGap=false;
 PlaneRef terrainBase;
 std::shared_ptr<const Terrain> terrain;
 LevelIdentity terrainLevel;
 std::optional<int> lockHeight;
 int numberHeight=0;
 void terrainPanel();
 bool wantsMapPose()const;
 Grid mapGrid(float w,float h,float z)const;
 void toggleMap();
 void mapCanvas(float w,float h);
 void setCoop(bool enabled);
 void coopBar(float w,float h);
 void laserOverlay(ImDrawList* dl);
 bool laserInput(Point p,bool available,bool erase);
 void releaseLaser();
 bool freeKey(ImGuiKey key)const;
 // Persistent input preferences; no pointer, focus, marks or grid is serialized.
 int padUiMode=0;bool padEntryEnabled=true;float padSpeed=1,padWheelScale=.8f,padWheelOpacity=1;
 bool padNavBusy=false;bool padLayout=false,padOpening=false,padUsed=false,padPointer=false,padReady=false,padQuick=false,padEraseTool=false,padConfirmClear=false;
 bool padWheel=false,padWheelVisible=false;int padWheelSelection=-1;double padWheelStarted=0;
 bool padEntrySample=false,padFenceLT=false,padFenceRT=false,padFenceLeft=false,padFenceRight=false;uint16_t padFenceButtons=0;
 int padPage=0;PadInput padInput{};uint16_t padPrevious=0,padPressed=0;
 bool padRt=false,padLt=false,padRtPrevious=false,padEraseConnected=false;Point padCursor{};
 float padWidth=0,padHeight=0;double padRepeatAt=0;uint16_t padDirection=0;
 std::string padStatus,padBindingStatus; PadBindings padBindings; uint32_t padHeld=0,padHeldPrevious=0;
 bool padDown(PadAction a)const{return (padHeld&padControlBit(padBindings.get(a)))!=0;}
 bool padHit(PadAction a)const{return ((padHeld&~padHeldPrevious)&padControlBit(padBindings.get(a)))!=0;}
 void padBindingsPanel();bool assignPadBinding(PadAction action,PadControl control);
 bool padMenu()const{return padWheel||padQuick||settingsOpen||cameraPickerOpen||reportOpen;}
 void openFromPad();void resetPadGesture();void padPrepare(const PadInput& input);
 void padActions(float width,float height);void padPanel(float width,float height);void padCanvas(float width,float height);
 void drawPadWheel(float width,float height);void applyPadWheel(int index);void choosePadTool(int index);void gridTuningPanel();
 Document document;Grid grid;Kind tool=Kind::Stroke;
 bool gridFromGame=false,gridPlaneOverride=false;float gridPlaneZ=1;
 // Only the user's flip choice persists, separately for each raw direction
 // category. A normal camera must not inherit a reflected camera's correction.
 std::array<int,8> gridDirections{{0,-1,-1,-1,-1,-1,-1,-1}};
 Grid gameGridBase;int gridDirectionCategory=0,gridDirection=0;
 float gridOutputWidth=0,gridOutputHeight=0;bool gridDirectionPending=false;
 bool gridConfirmed=false,gridPinned=false;bool editing=false,gridEnabled=false,tint=false,monochromeTint=false,cameraPickerOpen=false,wantExit=false;
 Grid pickerPreviousGrid;bool pickerPreviousPinned=false;uint64_t cameraPreviewAdoptions=0;
 GridRefresh gridRefresh;
 bool gridPreferScene=true; // One request only; never persisted.
 bool gridRecoveryActive=false,gridRecoveryScene=false;
 std::unique_ptr<CameraOption> recoveryOption;
 int recoveryAspect=0,recoveryFit=0,pickerAspect=0,pickerFit=0;
 bool updateRecoveryMapping(int aspect,int fit);
 uint64_t availableUpdate=0;
 ErrorId gameBuildWarning=ErrorId::None;
 LevelWatch levelWatch;bool autoClearOnLevel=false,levelPaused=false,gridLevelSettling=false;
 bool pressureEnabled=false,smoothEnabled=false;
 float smoothing=.45f,penPressure=0;
 Point lastRawPen{};
 bool penStroke=false;
 float penWidth=3,eraseRadius=18,pinRadius=26,markOpacity=.78f,tintOpacity=.18f;
 std::array<uint32_t,5> colors{{IM_COL32(238,111,113,255),IM_COL32(255,255,255,255),IM_COL32(113,187,244,255),IM_COL32(128,214,163,255),IM_COL32(240,204,109,255)}};
 int colorIndex=0;uint32_t selectedColor()const{return colors[colorIndex];}
 Bindings bindings;bool settingsOpen=false;int capturingBinding=-1;int captureAfterFrame=0;bool inputSuppressed=false;
 ImGuiKey captureKey=ImGuiKey_None;ImGuiKeyChord captureMods=0;
 std::string bindingStatus,preferencesStatus="设置与键位会自动保存，重启游戏后恢复";ErrorId inputError=ErrorId::None;float numberRadius=26;ImFont* numberFont=nullptr;std::string status;
 std::vector<CameraOption> cameraOptions;int selectedCamera=-1,pickerFlip=0,pickerPlaceFrames=0;
 bool reportOpen=false,reportRequested=false,reportCopyRequested=false,reportBusy=false;std::string reportError,reportFeedback;
 ReportDiagnostics reportContext;
 bool pickerRefreshRequested=false,pickerCollecting=false,pickerHeightOverride=false;
 float pickerWidth=0,pickerHeight=0,pickerZ=1;
 Mark current;bool drawing=false,erasing=false,eraseChanged=false;Snapshot eraseBefore;Point eraseLast;
 bool numbering=false,numberConnected=false,numberChanged=false;Snapshot numberBefore;Point numberLast;std::set<Terrain::Key> numberedCells;
 float oldWidth=0,oldHeight=0,uiScale=1;
 Point panelMin{},panelMax{};
 void frame(float width,float height);
 void acceptDetection(const Detection& result);
 void acceptGameGrid(const Grid& result,int directionCategory,float width,float height,float planeZ);
 void adjustGridDirection(int direction);
 void confirmGridDirection();
 void rejectGameGrid(ErrorId error);
 bool observeLevel(const LevelIdentity* identity,uint64_t now);
 bool setEditing(bool enabled);
 void requestGrid(bool resized=false);
 void requestImmediateGrid(){gridLevelSettling=false;requestGrid();gridEnabled=true;}
 void requestOriginalGrid(){requestImmediateGrid();gridPreferScene=false;}
 void finishGesture();
 void cancelGesture(){drawing=false;current.points.clear();}
 void startCameraPicker();void cancelCameraPicker(bool restorePrevious=true);
 bool snappingReady()const{return gridEnabled&&gridConfirmed&&!levelPaused&&!cameraPickerOpen&&!reportOpen&&grid.usable();}
 void acceptCameraOptions(const std::vector<CameraOption>& options,float width,float height);
 void acceptCameraRecoveryOptions(const std::vector<CameraOption>& options,float width,float height);
 void selectCamera(int index);Grid cameraPickerPreview()const;const CameraOption* selectedCameraOption()const;
 bool adoptCameraPreview();void failCameraPicker(ErrorId error);
 void resize(float width,float height);
 bool hasReportableError()const;
 void openErrorReport();void checkReportCamera();
 ReportDiagnostics reportDiagnostics()const;
private:
 void reportButton();void errorReportPanel(float width,float height);
 void panel();void cameraPickerPanel(float width,float height);void settingsPanel();void shortcuts();void numberCells(Point cell);void restartNumbers();void canvas(float width,float height);void drawMark(ImDrawList* dl,const Mark&m,bool preview=false);void drawGrid(ImDrawList* dl,float width,float height,const Grid* preview=nullptr);
};
}
