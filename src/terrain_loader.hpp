#pragma once
#include "terrain.hpp"
#include <atomic>
#include <new>
#include <windows.h>

namespace sketch {
// One bounded read at a time. Keep the DLL loaded for the worker and publish
// only an immutable result. Never join a thread in Present or DllMain.
class TerrainLoader {
 struct Job{
  std::filesystem::path file;
  LevelIdentity level;
  std::shared_ptr<const Terrain> result;
  std::atomic<bool> done{false};
 };
 struct Work{std::shared_ptr<Job> job;HMODULE module;};
 std::shared_ptr<Job> pending;
 static DWORD WINAPI worker(void* data){
  auto work=static_cast<Work*>(data);
  auto module=work->module;
  {
   auto job=std::move(work->job);delete work;
   try{
    job->result=std::make_shared<Terrain>(terrain_io::load(job->file,job->level.name));
   }catch(...){job->result.reset();}
   job->done.store(true,std::memory_order_release);
  }
  FreeLibraryAndExitThread(module,0);
 }
public:
 // Null means pending. An empty Terrain means use the usual plane for this level.
 std::shared_ptr<const Terrain> poll(const std::wstring& directory,const LevelIdentity& level){
  if(!level.valid()||directory.empty())return {};
  if(pending){
   if(!pending->done.load(std::memory_order_acquire))return {};
   if(pending->level==level){
    if(!pending->result)pending->result=std::make_shared<Terrain>();
    return pending->result;
   }
  }
  pending=std::make_shared<Job>();
  pending->file=std::filesystem::path(directory)/L"data"/L"levels.package";
  pending->level=level;
  HMODULE module=nullptr;
  if(GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS,reinterpret_cast<LPCWSTR>(&worker),&module)){
   auto work=new(std::nothrow) Work{pending,module};
   if(work){
    HANDLE thread=CreateThread(nullptr,0,&worker,work,0,nullptr);
    if(thread){CloseHandle(thread);return {};}
    delete work;
   }
   FreeLibrary(module);
  }
  pending->done.store(true);
  return {};
 }
};
}
