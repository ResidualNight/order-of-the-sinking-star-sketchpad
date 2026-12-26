#pragma once
#include "core.hpp"
#include <string>
#include <optional>
#include <array>
#include <set>
#include <cstring>
#include <fstream>
#include <filesystem>
#include <string_view>
namespace sketch {
// Coordinates are global grid cells. A cell may have more than one exposed surface.
struct Terrain {
 struct Tile {PlaneRef plane;Point xy,center;};
 using Key=std::array<int,3>;
 std::set<Key> floors;
 std::set<int> heights;
 bool has(int x,int y,int z)const{
  return floors.count({x,y,z})!=0;
 }
 // Project a bounded neighbourhood around the pointer on each candidate
 // plane. Compare cell-relative distances so near and far layers compete
 // equally. Prefer the upper floor when two cell centres coincide.
 template<class View>
 std::optional<Tile> nearby(Point p,std::optional<int> lock,View view,std::vector<Tile>& tiles)const{
  tiles.clear();
  float best=INFINITY;std::optional<Tile> hit;
  for(int z:heights){
   if(lock&&z!=*lock)continue;
   auto plane=view(float(z));if(!plane)continue;
   const Grid& g=plane->grid;
   auto q=g.world(p);
   if(!(std::abs(q.x)<1e6f&&std::abs(q.y)<1e6f))continue;
   int cx=int(std::round(q.x)),cy=int(std::round(q.y));
   for(int y=cy-2;y<=cy+2;++y)for(int x=cx-2;x<=cx+2;++x){
    if(!has(x,y,z))continue;
    Point xy{float(x),float(y)},center=g.project(xy);
    if(!(std::abs(center.x)<1e6f&&std::abs(center.y)<1e6f))continue;
    tiles.push_back({plane,xy,center});
    float d=distance(q,xy);
    if(x==cx&&y==cy&&d<=best){hit=tiles.back();best=d;}
   }
  }
  return hit;
 }
 void insert(int x,int y,int z){
  floors.insert({x,y,z});heights.insert(z);
 }
};
// Read only the active level's static Wall_Set occupancy, never modify game data.
// A set stores an integer offset, xyz extents and a packed x-fastest bit array.
namespace terrain_io {
struct Span {
 const unsigned char* p;size_t n;
 bool skip(size_t length){if(length>n)return false;p+=length;n-=length;return true;}
 template<typename T>bool take(T& v){
  if(sizeof v>n)return false;std::memcpy(&v,p,sizeof v);return skip(sizeof v);
 }
 template<typename T>bool at(size_t i,T& v)const{Span s=*this;return s.skip(i)&&s.take(v);}
};
inline bool position(Span data,Terrain::Key& pos){
 for(uint16_t i=0;i<3;i++){
  uint16_t tag;if(!data.at(0,tag))return false;
  if(tag!=i)continue;
  float v;
  if(!data.at(6,v)||!std::isfinite(v)||std::abs(v)>10000||std::abs(v-std::round(v))>.02f||!data.skip(11))return false;
  pos[i]=int(std::round(v));
 }
 return true;
}
inline bool wall(Span data,std::set<Terrain::Key>& solid,size_t& budget){
 Terrain::Key pos{};if(!position(data,pos))return false;
 for(size_t i=0;i+33+19<=data.n;++i){
  if(data.p[i]!=0xfd||data.p[i+1]!=3||data.p[i+2]!=16)continue;
  int32_t size[3]={};uint64_t cells=1;
  for(int j=0;j<3;j++){
   size_t k=i+j*11;
   if(data.p[k]!=0xfd||data.p[k+1]!=3+j||data.p[k+2]!=16||!data.at(k+7,size[j])||size[j]<1||size[j]>2048)return false;
   cells*=size[j];
  }
  if(cells>budget)return false;
  size_t k=i+33;uint64_t words=0,check=0;
  if(data.p[k]!=0xfd||data.p[k+1]!=6||data.p[k+2]!=16||!data.at(k+11,words)||words!=(cells+63)/64)return false;
  size_t start=k+19,end=start+size_t(words)*8;
  if(!data.at(end+11,check)||check!=cells||data.p[end]!=0xfd||data.p[end+1]!=7||data.p[end+2]!=16)return false;
  size_t off=i;
  for(int j=2;j>=0;--j){
   if(off<11||data.p[off-11]!=0xfd||data.p[off-10]!=j||data.p[off-9]!=16)continue;
   int32_t d=0;if(!data.at(off-4,d)||d < -10000||d>10000)return false;
   pos[j]+=d;off-=11;
  }
  budget-=size_t(cells);
  for(size_t b=0;b<cells;++b)if(data.p[start+b/8]&(1u<<(b%8))){
   if(solid.size()>=300000)return false;
   solid.insert({pos[0]+int(b%size[0]),pos[1]+int((b/size[0])%size[1]),pos[2]+int(b/size[0]/size[1])});
  }
  return true;
 }
 return false;
}
inline Terrain parse(Span data){
 uint32_t magic=0,records=0;uint16_t version=0;uint64_t header=0,types=0;
 if(!data.take(magic)||magic!=0x79746e65||!data.take(version)||version!=7||
    !data.take(header)||header!=25||!data.take(types)||types>512)return {};
 int wallType=-1;
 for(int i=0;i<int(types);++i){
  uint64_t n=0;if(!data.take(n)||n>128||n>data.n)return {};
  std::string_view name(reinterpret_cast<const char*>(data.p),size_t(n));
  if(name=="Wall_Set"){if(wallType!=-1)return {};wallType=i;}
  if(!data.skip(size_t(n)+8))return {};
 }
 if(wallType<0||!data.take(records)||records>200000)return {};
 std::set<Terrain::Key> solid;size_t budget=4000000;
 for(uint32_t i=0;i<records;i++){
  uint32_t id=0,bytes=0;uint16_t type=0;
  if(!data.take(id)||!data.take(type)||type>=types||!data.take(bytes)||bytes>data.n)return {};
  Span row{data.p,bytes};data.skip(bytes);
  if(type==wallType&&!wall(row,solid,budget))return {};
 }
 Terrain result;
 for(auto p:solid){++p[2];if(!solid.count(p))result.insert(p[0],p[1],p[2]);}
 if(result.heights.size()>128)return {};
 return result;
}
// Match one validated level name inside the archive, never as a filesystem path.
inline Terrain load(const std::filesystem::path& file,const std::string& level){
 if(level.empty()||level.size()>128)return {};
 std::ifstream f(file,std::ios::binary|std::ios::ate);if(!f)return {};
 auto length=f.tellg();if(length<128)return {};
 f.seekg(0);uint64_t first[3]{};
 if(!f.read(reinterpret_cast<char*>(first),24)||first[0]!=0x1706d6973ULL)return {};
 uint64_t toc=first[2];
 if(toc<64||toc>uint64_t(length)-64||uint64_t(length)-toc>8*1024*1024)return {};
 f.seekg(toc);std::vector<unsigned char> bytes(static_cast<size_t>(uint64_t(length)-toc));
 if(!f.read(reinterpret_cast<char*>(bytes.data()),bytes.size()))return {};
 Span list{bytes.data(),bytes.size()};uint64_t sig=0,n=0;
 if(!list.take(sig)||sig!=0x21636f74||!list.take(n)||n>100000||!list.skip(48))return {};
 const auto target="data-common/"+level+".entities";
 uint64_t start=0,lengthBytes=0;
 for(uint64_t i=0;i<n;i++){
  uint32_t len=0;uint64_t size=0,offset=0;
  if(!list.take(len)||len>512||list.n<=len||list.p[len]!=0)return {};
  std::string_view name(reinterpret_cast<const char*>(list.p),len);
  if(!list.skip(len+1)||!list.take(size)||!list.take(offset)||offset>toc||size>toc-offset)return {};
  if(name==target){
   if(lengthBytes||!size||size>32*1024*1024)return {};
   start=offset;lengthBytes=size;
  }
 }
 if(!lengthBytes||!f.seekg(start))return {};
 bytes.resize(size_t(lengthBytes));
 if(!f.read(reinterpret_cast<char*>(bytes.data()),lengthBytes))return {};
 return parse({bytes.data(),bytes.size()});
}
}
}
