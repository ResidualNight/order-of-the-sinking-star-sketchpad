#pragma once
#include <cstdint>
#include <string_view>
namespace sketch {
struct GameLayout {const char* sha256;uintptr_t managerRva;const char* name;int64_t settingsSize=1320;};
inline constexpr GameLayout GameLayouts[]={
 {"0ae10a513dae25286fe93d0db4fa8a2df9a473bc07e1734e12bc1ad30166db1c",0xb69600,"r67271"},
 {"d802098b7cb85eadfc733b88d1554042fad950c572e916febea3f669a474a549",0xb68618,"steam-26249670"},
 {"978b302fd0952e4ea8d869553aec875d9c635278a7d0f8cdb752f5a797a370aa",0xb744d0,"steam-26466613"},
 {"e5d5d928fab492fdd5ef978133e00c85b897144850aaed8b3291d758980c1a4a",0xb7b6f0,"steam-26787118"},
 {"69ddb71fb6768a097f9bff204201f3a9ce960f1a325f5ed3a5c9160dc64a6ae8",0xb6cd58,"steam-26825502"},
 {"ce1354b2da55db9c45c16c479de39c3b0857eed1f1dae07a43f61249259d16be",0xb81778,"steam-27423988",1336},
 {"7d7b2fcf7f8001771252d6d928be591018a360fa80374da7046f0504543a613e",0xb82658,"steam-27506648",1336}
};
inline const GameLayout* knownGameLayout(std::string_view hash){for(const auto& layout:GameLayouts)if(hash==layout.sha256)return &layout;return nullptr;}
inline const char* gameLayoutName(uintptr_t managerRva){for(const auto& layout:GameLayouts)if(managerRva==layout.managerRva)return layout.name;return "unknown";}
}
