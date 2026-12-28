#pragma once
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <vector>
#include <limits>
#include <memory>
#include "level_watch.hpp"

namespace sketch {
struct Point {
 float x=0,y=0;
 // Only freehand samples carry a non-unit width. Geometry operators produce
 // ordinary positions; clipping interpolates this attribute explicitly.
 float inkScale=1;
 Point operator+(Point b)const{return{x+b.x,y+b.y};} Point operator-(Point b)const{return{x-b.x,y-b.y};} Point operator*(float s)const{return{x*s,y*s};} };
inline float dot(Point a,Point b){return a.x*b.x+a.y*b.y;}
inline float length(Point a){return std::sqrt(dot(a,a));}
inline float distance(Point a,Point b){return length(a-b);}
inline float segmentDistance(Point p,Point a,Point b){auto d=b-a; float q=dot(d,d);return distance(p,a+d*(q>0?std::clamp(dot(p-a,d)/q,0.f,1.f):0.f));}
struct Grid {
 static constexpr float MaxCellCoordinate=1e6f;
 Point origin{},u{60,0},v{0,60}; float px=0,py=0;bool valid=false; float confidence=0;
 Point anchor{};
 Point world(Point screen)const{return cell(screen)+anchor;}
 Point project(Point worldPoint)const{
  Point local=worldPoint-anchor;
  return denominator(local.x,local.y)>.01f?at(local.x,local.y):Point{NAN,NAN};
 }
 void scaleStep(float factor){u=u*factor;v=v*factor;px*=factor;py*=factor;}
 // Reflect screen coordinates, including the projective numerator. Negating a
 // grid axis alone only relabels cells and cannot correct a mirrored image.
 Grid reflected(float width,float height,bool horizontal,bool vertical)const{
  Grid result=*this;
  if(horizontal){result.origin.x=width-origin.x;result.u.x=width*px-u.x;result.v.x=width*py-v.x;}
  if(vertical){result.origin.y=height-origin.y;result.u.y=height*px-u.y;result.v.y=height*py-v.y;}
  return result;
 }
 float denominator(float x,float y)const{return 1+px*x+py*y;}
 Point at(float x,float y)const{float d=denominator(x,y);if(std::abs(d)<.00001f)return{NAN,NAN};return(origin+u*x+v*y)*(1/d);}
 float determinant()const{Point a=at(1,0)-origin,b=at(0,1)-origin;return a.x*b.y-a.y*b.x;}
 bool usable()const{return valid&&std::isfinite(determinant())&&length(at(1,0)-origin)>=8&&length(at(0,1)-origin)>=8&&std::abs(determinant())>32;}
 Point cell(Point p)const{float a=u.x-p.x*px,b=v.x-p.x*py,c=u.y-p.y*px,d=v.y-p.y*py,det=a*d-b*c;Point q=p-origin;if(std::abs(det)<.00001f)return{NAN,NAN};return{(q.x*d-b*q.y)/det,(a*q.y-q.x*c)/det};}
 Point snap(Point p)const{if(!usable())return p;Point q=cell(p);if(!std::isfinite(q.x)||!std::isfinite(q.y)||std::abs(q.x)>MaxCellCoordinate||std::abs(q.y)>MaxCellCoordinate)return p;Point result=at(std::round(q.x),std::round(q.y));return std::isfinite(result.x)&&std::isfinite(result.y)?result:p;}
 bool visibleCells(float width,float height,int& x0,int& x1,int& y0,int& y1)const{
  if(!usable()||!std::isfinite(width)||!std::isfinite(height)||width<=0||height<=0)return false;
  double xmin=INFINITY,ymin=INFINITY,xmax=-INFINITY,ymax=-INFINITY;Point corners[]={{0,0},{width,0},{width,height},{0,height}};
  for(auto p:corners){auto q=cell(p);if(!std::isfinite(q.x)||!std::isfinite(q.y)||std::abs(q.x)>MaxCellCoordinate||std::abs(q.y)>MaxCellCoordinate)return false;
   xmin=std::min(xmin,double(q.x));xmax=std::max(xmax,double(q.x));ymin=std::min(ymin,double(q.y));ymax=std::max(ymax,double(q.y));}
  xmin=std::floor(xmin)-1;xmax=std::ceil(xmax)+1;ymin=std::floor(ymin)-1;ymax=std::ceil(ymax)+1;
  if(xmax-xmin>220||ymax-ymin>220)return false;
  x0=int(xmin);x1=int(xmax);y0=int(ymin);y1=int(ymax);return true;
 }
 static Grid fromQuad(const std::vector<Point>&corners,int columns,int rows){
  Grid result;if(corners.size()!=4||columns<1||rows<1||columns>200||rows>200)return result;
  float sign=0;for(int i=0;i<4;i++){Point a=corners[(i+1)%4]-corners[i],b=corners[(i+2)%4]-corners[(i+1)%4];float cross=a.x*b.y-a.y*b.x;if(std::abs(cross)<1)return result;if(i==0)sign=cross;else if(sign*cross<=0)return result;}
  double matrix[8][9]{};Point cells[]={{-.5f,-.5f},{columns-.5f,-.5f},{columns-.5f,rows-.5f},{-.5f,rows-.5f}};
  for(int i=0;i<4;i++){double x=cells[i].x,y=cells[i].y,X=corners[i].x,Y=corners[i].y;double*rx=matrix[i*2],*ry=matrix[i*2+1];rx[0]=x;rx[1]=y;rx[2]=1;rx[6]=-X*x;rx[7]=-X*y;rx[8]=X;ry[3]=x;ry[4]=y;ry[5]=1;ry[6]=-Y*x;ry[7]=-Y*y;ry[8]=Y;}
  for(int col=0;col<8;col++){int pivot=col;for(int row=col+1;row<8;row++)if(std::abs(matrix[row][col])>std::abs(matrix[pivot][col]))pivot=row;if(std::abs(matrix[pivot][col])<1e-10)return result;if(pivot!=col)for(int j=col;j<9;j++)std::swap(matrix[col][j],matrix[pivot][j]);double scale=matrix[col][col];for(int j=col;j<9;j++)matrix[col][j]/=scale;for(int row=0;row<8;row++)if(row!=col){double factor=matrix[row][col];for(int j=col;j<9;j++)matrix[row][j]-=factor*matrix[col][j];}}
  double a[8];for(int i=0;i<8;i++)a[i]=matrix[i][8];result.origin={float(a[2]),float(a[5])};result.u={float(a[0]),float(a[3])};result.v={float(a[1]),float(a[4])};result.px=float(a[6]);result.py=float(a[7]);result.valid=true;result.confidence=1;
  if(!result.usable())result.valid=false;return result;
 }
};
enum class Kind{Stroke,Arrow,Pin,Number};
struct MapPlane{Grid grid;LevelIdentity level;float z;};
using PlaneRef=std::shared_ptr<const MapPlane>;
struct Mark{
 Kind kind=Kind::Stroke;std::vector<Point> points;uint32_t color=0x00b9daef;float width=3;int number=0;float radius=25;
 // Screen points are a render/hit-test cache. World points survive undo and camera changes.
 PlaneRef plane,tipPlane;
 std::vector<Point> world;
 bool hidden=false;
 bool capture(const PlaneRef& target){
  if(!target)return !plane;
  if(plane&&plane->level!=target->level)return false;
  // The first endpoint stays on its original floor. A drag (or second
  // controller press) can finish the arrow on a different floor.
  if(kind==Kind::Arrow&&plane&&world.size()==2&&points.size()==2){
   const auto& old=tipPlane?tipPlane:plane;
   if(distance(old->grid.project(world.back()),points.back())<.0001f)return true;
   auto tip=target->grid.world(points.back());
   if(!(std::abs(tip.x)<=1e6f&&std::abs(tip.y)<=1e6f&&
        distance(target->grid.project(tip),points.back())<.5f))return false;
   world.back()=tip;tipPlane=plane->z==target->z?nullptr:target;return true;
  }
  if(plane&&plane->z!=target->z)return false;
  // Only the tail can be edited (arrow tip or final pen sample).
  size_t start=world.size();
  if(start&&start==points.size()&&distance(target->grid.project(world.back()),points.back())>0)--start;
  world.resize(points.size());
  for(size_t i=start;i<points.size();++i){
   auto p=target->grid.world(points[i]);
   if(!std::isfinite(p.x)||!std::isfinite(p.y)||std::abs(p.x)>1e6f||std::abs(p.y)>1e6f||
      !(distance(target->grid.project(p),points[i])<.5f))return false;
   world[i]=p;
  }
  plane=target;return true;
 }
 bool project(const PlaneRef& view,const PlaneRef& tip={}){
  hidden=true;
  if(!view||!plane||plane->level!=view->level||plane->z!=view->z||points.size()!=world.size())return false;
  for(size_t i=0;i<world.size();++i){
   bool end=tipPlane&&i==1;
   if(end&&(!tip||tip->level!=view->level||tip->z!=tipPlane->z))return false;
   auto p=(end?tip:view)->grid.project(world[i]);
   if(!std::isfinite(p.x)||!std::isfinite(p.y)||std::abs(p.x)>1e6f||std::abs(p.y)>1e6f)return false;
   points[i].x=p.x;points[i].y=p.y;
  }
  plane=view;if(tipPlane)tipPlane=tip;hidden=false;return true;
 }
};
struct Snapshot{std::vector<Mark> marks;int nextNumber=1;};
class Document{
public:
 std::vector<Mark> marks;int nextNumber=1;
 std::vector<Snapshot> undoStack,redoStack;
 Snapshot snapshot()const{return{marks,nextNumber};}
 void record(const Snapshot& before){undoStack.push_back(before);if(undoStack.size()>64)undoStack.erase(undoStack.begin());redoStack.clear();}
 // Continuous gestures append immediately and record their starting snapshot once on release.
 PlaneRef target;
 void appendToGesture(Mark mark){if(mark.capture(target))appendCaptured(std::move(mark));}
 void appendCaptured(Mark mark){mark.number=mark.kind==Kind::Number?nextNumber++:0;marks.push_back(std::move(mark));}
 void add(Mark mark){if(!mark.capture(target))return;record(snapshot());appendCaptured(std::move(mark));}
 void restartNumbers(){if(nextNumber==1)return;record(snapshot());nextNumber=1;}
 void clear(){if(marks.empty()&&nextNumber==1)return;record(snapshot());marks.clear();nextNumber=1;}
 bool undo(){if(undoStack.empty())return false;redoStack.push_back(snapshot());auto s=std::move(undoStack.back());undoStack.pop_back();marks=std::move(s.marks);nextNumber=s.nextNumber;return true;}
 bool redo(){if(redoStack.empty())return false;undoStack.push_back(snapshot());auto s=std::move(redoStack.back());redoStack.pop_back();marks=std::move(s.marks);nextNumber=s.nextNumber;return true;}
 void rescale(float sx,float sy){auto scale=[&](std::vector<Mark>& items){for(auto&m:items){for(auto&p:m.points){p.x*=sx;p.y*=sy;}m.width*=std::sqrt(sx*sy);m.radius*=std::sqrt(sx*sy);}};scale(marks);for(auto&s:undoStack)scale(s.marks);for(auto&s:redoStack)scale(s.marks);}
 // Subtract an exact circle from each polyline segment. New fragments never reconnect across an erased gap.
 bool eraseCircle(Point center,float radius){
  bool changed=false;std::vector<Mark> output;output.reserve(marks.size());
  for(auto&m:marks){
   if(m.hidden){output.push_back(m);continue;}
   if(m.points.empty())continue;
   if(m.kind==Kind::Pin||m.kind==Kind::Number){if(distance(center,m.points[0])<=radius+m.radius){changed=true;continue;}output.push_back(m);continue;}
   if(m.kind==Kind::Arrow){Point a=m.points[0],b=m.points.back();float n=length(b-a);Point d=n>.01f?(b-a)*(1/n):Point{1,0};Point normal{-d.y,d.x};float h=std::max(12.f,m.width*4);Point h1=b-d*h+normal*(h*.45f),h2=b-d*h-normal*(h*.45f);
    if(segmentDistance(center,a,b)<=radius+m.width*.5f||segmentDistance(center,b,h1)<=radius+m.width*.5f||segmentDistance(center,b,h2)<=radius+m.width*.5f){changed=true;continue;}output.push_back(m);continue;}
   auto extent=[&](Point p){return radius+m.width*.5f*p.inkScale;};
   if(m.points.size()==1){if(distance(center,m.points[0])<=extent(m.points[0])){changed=true;continue;}output.push_back(m);continue;}
   Mark fragment=m;fragment.points.clear();
   auto first=output.size();fragment.world.clear();
   auto flush=[&](){if(!fragment.points.empty()){output.push_back(fragment);fragment.points.clear();}};
   auto keep=[&](Point a,Point b){if(fragment.points.empty())fragment.points.push_back(a);else if(distance(fragment.points.back(),a)>.05f){flush();fragment.points.push_back(a);}if(distance(a,b)>.001f)fragment.points.push_back(b);};
   for(size_t i=1;i<m.points.size();++i){Point a=m.points[i-1],b=m.points[i],d=b-a,f=a-center;
    float r=.5f*(extent(a)+extent(b));
    auto cut=[&](float t){
     Point p=a+d*t;p.inkScale=a.inkScale+(b.inkScale-a.inkScale)*t;return p;
    };
    float aa=dot(d,d),bb=2*dot(f,d),cc=dot(f,f)-r*r;
    if(aa<.000001f){if(cc>0)keep(a,b);else{changed=true;flush();}continue;}
    float disc=bb*bb-4*aa*cc;
    if(disc<=0){if(cc>=0)keep(a,b);else{changed=true;flush();}continue;}
    float lo=std::max(0.f,(-bb-std::sqrt(disc))/(2*aa)),hi=std::min(1.f,(-bb+std::sqrt(disc))/(2*aa));
    if(lo>=hi){keep(a,b);continue;}changed=true;if(lo>0)keep(a,cut(lo));flush();if(hi<1)keep(cut(hi),b);
   }flush();
   // New cut points belong to the plane used for this hit test.
   if(m.plane)for(size_t i=first;i<output.size();++i)
    if(!output[i].capture(m.plane))return false;
  }
  if(changed)marks=std::move(output);return changed;
 }
 // Whole-mark capsule hit testing for the controller eraser. History is grouped
 // by the caller, as with eraseSweep; mouse erasure keeps its existing behavior.
 bool eraseWholeSweep(Point a,Point b,float radius){
  if(!std::isfinite(a.x)||!std::isfinite(a.y)||!std::isfinite(b.x)||!std::isfinite(b.y)||!std::isfinite(radius)||radius<0)return false;
  auto hitSegment=[&](Point c,Point d,float r){
   auto ab=b-a,cd=d-c,ac=c-a;float cross=ab.x*cd.y-ab.y*cd.x;
   if(std::abs(cross)>1e-8f){float u=(ac.x*cd.y-ac.y*cd.x)/cross,v=(ac.x*ab.y-ac.y*ab.x)/cross;if(u>=0&&u<=1&&v>=0&&v<=1)return true;}
   return std::min({segmentDistance(a,c,d),segmentDistance(b,c,d),segmentDistance(c,a,b),segmentDistance(d,a,b)})<=r;
  };
  auto end=std::remove_if(marks.begin(),marks.end(),[&](const Mark&m){
   if(m.hidden||m.points.empty())return false;
   if(m.kind==Kind::Pin||m.kind==Kind::Number)return segmentDistance(m.points[0],a,b)<=radius+m.radius;
   float r=radius+m.width*.5f;
   if(m.points.size()==1)return segmentDistance(m.points[0],a,b)<=radius+m.width*.5f*m.points[0].inkScale;
   for(size_t i=1;i<m.points.size();++i){
    auto p=m.points[i-1],q=m.points[i];
    if(hitSegment(p,q,radius+m.width*.25f*(p.inkScale+q.inkScale)))return true;
   }
   if(m.kind==Kind::Arrow){Point start=m.points.front(),tip=m.points.back();float n=length(tip-start);Point direction=n>.01f?(tip-start)*(1/n):Point{1,0},normal{-direction.y,direction.x};float h=std::max(12.f,m.width*4);return hitSegment(tip,tip-direction*h+normal*(h*.45f),r)||hitSegment(tip,tip-direction*h-normal*(h*.45f),r);}
   return false;
  });bool changed=end!=marks.end();marks.erase(end,marks.end());return changed;
 }
 bool eraseSweep(Point a,Point b,float radius){float len=distance(a,b);int steps=std::max(1,(int)std::ceil(len/std::max(1.f,radius*.45f)));bool changed=false;for(int i=0;i<=steps;++i)changed=eraseCircle(a+(b-a)*(float(i)/steps),radius)||changed;return changed;}
};
}
