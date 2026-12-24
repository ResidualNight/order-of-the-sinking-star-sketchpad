#pragma once
#include <cstdint>
#include <cstring>
#include <vector>

namespace sketch {
struct SettingsLayout {
 uintptr_t grid=0,name=0;
 bool operator==(const SettingsLayout& b)const{return grid==b.grid&&name==b.name;}
};

namespace metadata {
// Jai x64 reflection records. Only the small, named subset used by the reader
// is accepted. All reflection pointers must belong to the same mapped image.
struct Type {uint32_t tag,pad;int64_t size,count;uintptr_t name;};
struct Members {int64_t count;uintptr_t data;};
struct Member {int64_t length;uintptr_t name,type,offset;uint32_t flags;uint8_t unused[28];};
static_assert(sizeof(Type)==32&&sizeof(Members)==16&&sizeof(Member)==64);
struct Field {
 const char* name;uint32_t tag;int64_t size;
 uintptr_t offset=0,type=0;
};
template<class Read> class Reader {
 Read read;
 uintptr_t image,span;
 bool copy(uintptr_t p,void* out,size_t n)const{
  return p>=image&&n<=span&&p-image<=span-n&&read(p,out,n);
 }
 template<class T> bool get(uintptr_t p,T& out)const{return p%8==0&&copy(p,&out,sizeof(out));}
 bool named(uintptr_t p,int64_t n,const char* name)const{
  char buf[48];
  return n>0&&n<=int64_t(sizeof(buf))&&size_t(n)==std::strlen(name)&&copy(p,buf,size_t(n))&&!std::memcmp(buf,name,size_t(n));
 }
 template<size_t N> bool fields(uintptr_t p,const char* name,Field (&wanted)[N])const{
  Type header{};Members list{};
  if(!get(p,header)||header.tag!=7||!named(header.name,header.count,name)||
     !get(p+64,list)||list.count<int64_t(N)||list.count>256||list.data%8)return false;
  std::vector<Member> entries(size_t(list.count));
  if(!copy(list.data,entries.data(),entries.size()*sizeof(Member)))return false;
  for(const auto& m:entries){
   for(auto& field:wanted){
    if(m.length!=int64_t(std::strlen(field.name)))continue;
    char text[48];
    if(m.length>int64_t(sizeof(text))||!copy(m.name,text,size_t(m.length)))return false;
    if(std::memcmp(text,field.name,size_t(m.length)))continue;
    if(field.type||(m.flags&1)||!m.type)return false;
    Type t{};
    if(!get(m.type,t)||t.size!=field.size)return false;
    // Entity IDs use a distinct integer alias. Verify its underlying type.
    if(t.tag==18&&field.tag==0){
     uintptr_t target=0;
     if(!get(m.type+32,target)||!get(target,t)||t.size!=field.size)return false;
    }
    if(t.tag!=field.tag||t.size>header.size||
       m.offset>uintptr_t(header.size-t.size))return false;
    field.type=m.type;field.offset=m.offset;
   }
  }
  for(auto& field:wanted)if(!field.type)return false;
  return true;
 }
public:
 Reader(Read r,uintptr_t base,uintptr_t size):read(r),image(base),span(size){}
 bool settings(uintptr_t type,SettingsLayout& out)const{
  Type t{};
  if(image<=0x10000||span>0x10000000||image>UINTPTR_MAX-span||!get(type,t)||
     t.size<872||t.size>16384||t.size%8)return false;
  Field top[]={{"entity",7,816},{"grid",7,40},{"sound_level_name",3,16}};
  if(!fields(type,"Settings",top)||top[0].offset!=0)return false;
  auto grid=top[1].offset,name=top[2].offset;
  if(grid<816||name<816||grid%8||name%8||!(grid+40<=name||name+16<=grid))return false;
  // Verify the owner, id, type and lifetime fields used to anchor this read.
  Field entity[]={{"entity_manager",4,8},{"entity_id",0,4},{"entity_type",13,8},{"scheduled_for_destruction",2,1}};
  if(!fields(top[0].type,"Entity",entity)||entity[0].offset!=240||entity[1].offset!=256||
     entity[2].offset!=264||entity[3].offset!=280)return false;
  Field geo[]={{"squares_x",0,8},{"squares_y",0,8},{"num_squares",0,8},{"wrapping",2,1},{"corner",7,12}};
  if(!fields(top[1].type,"Gridlike",geo)||geo[0].offset||geo[1].offset!=8||
     geo[2].offset!=16||geo[3].offset!=24||geo[4].offset!=28)return false;
  Field xyz[]={{"x",0,4},{"y",0,4},{"z",0,4}};
  if(!fields(geo[4].type,"Vector3i",xyz)||xyz[0].offset||xyz[1].offset!=4||xyz[2].offset!=8)return false;
  out={grid,name};return true;
 }
};
}
// Known builds keep their exact size check. An unknown build must prove both
// fields from the live Settings type even when its size happens to match.
template<class Read> bool resolveSettings(Read read,uintptr_t type,int64_t expectedSize,
                                         uintptr_t image,uintptr_t span,SettingsLayout& out){
 if(!expectedSize)return metadata::Reader<Read>(read,image,span).settings(type,out);
 metadata::Type info{};char name[8]{};
 if(type<=0x10000||!read(type,&info,sizeof(info))||info.tag!=7||info.size!=expectedSize||
    info.count!=8||info.name<=0x10000||!read(info.name,name,8)||std::memcmp(name,"Settings",8))return false;
 if(info.size!=1320&&info.size!=1336)return false;
 out={816,info.size==1320?1296u:1304u};return true;
}
}
