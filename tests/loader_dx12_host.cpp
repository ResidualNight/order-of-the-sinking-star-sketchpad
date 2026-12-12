// Standalone hidden D3D12 process. ssloader is the only code that loads
// StarSketch.dll. The executable imports WINMM before DXGI, as in build 26825502.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <mmsystem.h>
#include <d3d12.h>
#include <dxgi1_6.h>
#include <wrl/client.h>
#include <cstdio>
#include <cstring>

using Microsoft::WRL::ComPtr;
#define CHECK(call) do { HRESULT hr_ = (call); if (FAILED(hr_)) { \
    std::printf("%s failed: %08lx\n", #call, static_cast<unsigned long>(hr_)); return 1; } } while (0)

int main(int argc, char** argv) {
    SetErrorMode(SEM_FAILCRITICALERRORS | SEM_NOGPFAULTERRORBOX);
    if (timeBeginPeriod(1) || timeEndPeriod(1)) return 2;
    bool present = GetModuleHandleW(L"StarSketch.dll") != nullptr;
    if (argc > 1 && !strcmp(argv[1], "conflict")) return present ? 3 : 0;
    if (!present) return 4;
    ComPtr<IDXGIFactory4> factory;
    CHECK(CreateDXGIFactory2(0, IID_PPV_ARGS(&factory)));
    ComPtr<IDXGIAdapter> warp;
    CHECK(factory->EnumWarpAdapter(IID_PPV_ARGS(&warp)));
    ComPtr<ID3D12Device> device;
    CHECK(D3D12CreateDevice(warp.Get(), D3D_FEATURE_LEVEL_11_0, IID_PPV_ARGS(&device)));
    D3D12_COMMAND_QUEUE_DESC q{};
    ComPtr<ID3D12CommandQueue> queue;
    CHECK(device->CreateCommandQueue(&q, IID_PPV_ARGS(&queue)));
    HWND window = CreateWindowExW(0, L"STATIC", L"StarSketch isolated DX12 test",
        WS_POPUP, 0, 0, 800, 450, nullptr, nullptr, GetModuleHandleW(nullptr), nullptr);
    if (!window) return 5;
    DXGI_SWAP_CHAIN_DESC1 desc{};
    desc.Width = 800; desc.Height = 450; desc.BufferCount = 2;
    desc.Format = DXGI_FORMAT_R8G8B8A8_UNORM;
    desc.SampleDesc.Count = 1;
    desc.BufferUsage = DXGI_USAGE_RENDER_TARGET_OUTPUT;
    desc.SwapEffect = DXGI_SWAP_EFFECT_FLIP_SEQUENTIAL;
    ComPtr<IDXGISwapChain1> chain;
    CHECK(factory->CreateSwapChainForHwnd(queue.Get(), window, &desc, nullptr, nullptr, &chain));
    // Clear the first backbuffer to black and keep it until the GPU has
    // copied the presented frame. A log alone cannot show that the hint drew.
    ComPtr<ID3D12Resource> color;
    CHECK(chain->GetBuffer(0, IID_PPV_ARGS(&color)));
    D3D12_DESCRIPTOR_HEAP_DESC heapDesc{};
    heapDesc.Type = D3D12_DESCRIPTOR_HEAP_TYPE_RTV;
    heapDesc.NumDescriptors = 1;
    ComPtr<ID3D12DescriptorHeap> rtv;
    CHECK(device->CreateDescriptorHeap(&heapDesc, IID_PPV_ARGS(&rtv)));
    auto handle = rtv->GetCPUDescriptorHandleForHeapStart();
    device->CreateRenderTargetView(color.Get(), nullptr, handle);
    ComPtr<ID3D12CommandAllocator> allocator;
    CHECK(device->CreateCommandAllocator(D3D12_COMMAND_LIST_TYPE_DIRECT, IID_PPV_ARGS(&allocator)));
    ComPtr<ID3D12GraphicsCommandList> commands;
    CHECK(device->CreateCommandList(0, D3D12_COMMAND_LIST_TYPE_DIRECT, allocator.Get(), nullptr, IID_PPV_ARGS(&commands)));
    auto transition = [&](D3D12_RESOURCE_STATES before, D3D12_RESOURCE_STATES after) {
        D3D12_RESOURCE_BARRIER b{};
        b.Type = D3D12_RESOURCE_BARRIER_TYPE_TRANSITION;
        b.Transition.pResource = color.Get();
        b.Transition.StateBefore = before;
        b.Transition.StateAfter = after;
        commands->ResourceBarrier(1, &b);
    };
    transition(D3D12_RESOURCE_STATE_PRESENT, D3D12_RESOURCE_STATE_RENDER_TARGET);
    const float black[4] = {0, 0, 0, 1};
    commands->ClearRenderTargetView(handle, black, 0, nullptr);
    transition(D3D12_RESOURCE_STATE_RENDER_TARGET, D3D12_RESOURCE_STATE_PRESENT);
    CHECK(commands->Close());
    ID3D12CommandList* lists[] = {commands.Get()};
    queue->ExecuteCommandLists(1, lists);
    CHECK(chain->Present(0, 0));
    auto texture = color->GetDesc();
    UINT64 bytes = 0;
    D3D12_TEXTURE_COPY_LOCATION dst{}, src{};
    dst.Type = D3D12_TEXTURE_COPY_TYPE_PLACED_FOOTPRINT;
    device->GetCopyableFootprints(&texture, 0, 1, 0, &dst.PlacedFootprint, nullptr, nullptr, &bytes);
    D3D12_HEAP_PROPERTIES heap{};
    heap.Type = D3D12_HEAP_TYPE_READBACK;
    D3D12_RESOURCE_DESC buf{};
    buf.Dimension = D3D12_RESOURCE_DIMENSION_BUFFER;
    buf.Width = bytes; buf.Height = 1; buf.DepthOrArraySize = 1; buf.MipLevels = 1;
    buf.SampleDesc.Count = 1; buf.Layout = D3D12_TEXTURE_LAYOUT_ROW_MAJOR;
    ComPtr<ID3D12Resource> readback;
    CHECK(device->CreateCommittedResource(&heap, D3D12_HEAP_FLAG_NONE, &buf,
        D3D12_RESOURCE_STATE_COPY_DEST, nullptr, IID_PPV_ARGS(&readback)));
    dst.pResource = readback.Get();
    src.Type = D3D12_TEXTURE_COPY_TYPE_SUBRESOURCE_INDEX;
    src.pResource = color.Get();
    CHECK(commands->Reset(allocator.Get(), nullptr));
    transition(D3D12_RESOURCE_STATE_PRESENT, D3D12_RESOURCE_STATE_COPY_SOURCE);
    commands->CopyTextureRegion(&dst, 0, 0, 0, &src, nullptr);
    transition(D3D12_RESOURCE_STATE_COPY_SOURCE, D3D12_RESOURCE_STATE_PRESENT);
    CHECK(commands->Close());
    queue->ExecuteCommandLists(1, lists);
    ComPtr<ID3D12Fence> ready;
    CHECK(device->CreateFence(0, D3D12_FENCE_FLAG_NONE, IID_PPV_ARGS(&ready)));
    CHECK(queue->Signal(ready.Get(), 1));
    CHECK(ready->SetEventOnCompletion(1, nullptr));
    unsigned char* data = nullptr;
    CHECK(readback->Map(0, nullptr, reinterpret_cast<void**>(&data)));
    unsigned lit = 0, outside = 0;
    for (unsigned y = 0; y < desc.Height; ++y)
        for (unsigned x = 0; x < desc.Width; ++x) {
            auto pixel = data + dst.PlacedFootprint.Offset + y * dst.PlacedFootprint.Footprint.RowPitch + 4 * x;
            if (pixel[0] > 100 && pixel[1] > 90) {
                if (x < 320 && y > 340) ++lit; else ++outside;
            }
        }
    readback->Unmap(0, nullptr);
    std::printf("Backbuffer: %u bright pixels at lower left, %u outside\n", lit, outside);
    fflush(stdout);
    if (lit < 50 || outside > 0) return 10;
    color.Reset();
    CHECK(chain->Present(0, 0));
    CHECK(chain->ResizeBuffers(2, 640, 360, desc.Format, 0));
    DXGI_PRESENT_PARAMETERS params{};
    CHECK(chain->Present1(0, 0, &params));
    CHECK(chain->Present1(0, 0, &params));
    ComPtr<ID3D12Fence> fence;
    CHECK(device->CreateFence(0, D3D12_FENCE_FLAG_NONE, IID_PPV_ARGS(&fence)));
    CHECK(queue->Signal(fence.Get(), 1));
    HANDLE done = CreateEventW(nullptr, FALSE, FALSE, nullptr);
    if (!done) return 6;
    CHECK(fence->SetEventOnCompletion(1, done));
    if (WaitForSingleObject(done, 10000) != WAIT_OBJECT_0) return 7;
    CloseHandle(done);
    CHECK(device->GetDeviceRemovedReason());
    DestroyWindow(window);
    auto result = std::fopen("frame-check.txt", "w");
    if (!result) return 11;
    std::fprintf(result, "WARP frame verified: %u bright pixels in hint region, %u outside\n", lit, outside);
    if (std::fclose(result)) return 12;
    puts("D3D12 WARP: Present, ResizeBuffers, Present1 and queue fence passed");
    return 0;
}
