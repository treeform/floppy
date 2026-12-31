#define _WIN32_WINNT 0x0a00
#define _WIN32_IE 0x0a00
#define COBJMACROS
#define UNICODE
#define _UNICODE
#include <windows.h>
#include <shlobj.h>
#include <shellapi.h>

int floppyProperties(const WCHAR *path) {
    return SHObjectProperties(GetActiveWindow(), SHOP_FILEPATH, path, NULL);
}

// Explorer's CF_HDROP is a double-NUL-terminated list of UTF-16 paths.
static BOOL setCutEffect(void) {
    UINT format = RegisterClipboardFormatW(CFSTR_PREFERREDDROPEFFECT);
    HGLOBAL data = GlobalAlloc(GHND, sizeof(DWORD));
    if (!data) return FALSE;
    DWORD *effect = GlobalLock(data);
    if (effect) {
        *effect = DROPEFFECT_MOVE;
        GlobalUnlock(data);
        if (format && SetClipboardData(format, data)) return TRUE;
    }
    GlobalFree(data);
    return FALSE;
}

int floppyPutFiles(const WCHAR *paths, int cut) {
    const WCHAR *end = paths;
    while (*end) end += wcslen(end) + 1;
    SIZE_T bytes = (end - paths + 1) * sizeof(WCHAR);
    HGLOBAL data = GlobalAlloc(GHND, sizeof(DROPFILES) + bytes);
    if (!data) return FALSE;
    DROPFILES *drop = GlobalLock(data);
    if (drop) {
        drop->pFiles = sizeof(DROPFILES);
        drop->fWide = TRUE;
        memcpy(drop + 1, paths, bytes);
        GlobalUnlock(data);
        if (OpenClipboard(GetActiveWindow())) {
            BOOL ok = EmptyClipboard() && (!cut || setCutEffect()) &&
                      SetClipboardData(CF_HDROP, data);
            CloseClipboard();
            if (ok) return TRUE; // The clipboard now owns the handle.
        }
    }
    GlobalFree(data);
    return FALSE;
}

DWORD floppyGetFiles(void (*receive)(void *, const WCHAR *), void *ctx) {
    if (!IsClipboardFormatAvailable(CF_HDROP) || !OpenClipboard(GetActiveWindow())) return 0;
    HDROP drop = GetClipboardData(CF_HDROP);
    DWORD sequence = 0;
    if (drop) {
        HGLOBAL data = GetClipboardData(RegisterClipboardFormatW(CFSTR_PREFERREDDROPEFFECT));
        if (data && GlobalSize(data) >= sizeof(DWORD)) {
            const DWORD *effect = GlobalLock(data);
            if (effect) {
                if (*effect == DROPEFFECT_MOVE) sequence = GetClipboardSequenceNumber();
                GlobalUnlock(data);
            }
        }
        UINT count = DragQueryFileW(drop, UINT_MAX, NULL, 0);
        WCHAR *path = malloc(32768 * sizeof(WCHAR));
        if (path) {
            for (UINT i = 0; i < count; ++i) {
                UINT len = DragQueryFileW(drop, i, NULL, 0);
                if (len && len < 32768 && DragQueryFileW(drop, i, path, len + 1) == len)
                    receive(ctx, path);
            }
            free(path);
        }
    }
    CloseClipboard();
    return sequence;
}

// A slow transfer must never clear something copied in the meantime.
void floppyFinishCut(DWORD sequence) {
    if (sequence && OpenClipboard(GetActiveWindow())) {
        if (sequence == GetClipboardSequenceNumber()) EmptyClipboard();
        CloseClipboard();
    }
}

// Use the same parent and child item IDs to reveal or drag the selection.
HRESULT floppySelection(const WCHAR *folder, const WCHAR *paths, int count, int drag) {
    PIDLIST_ABSOLUTE parent = ILCreateFromPathW(folder);
    PIDLIST_ABSOLUTE *items = calloc(count, sizeof(*items));
    PCUITEMID_CHILD *children = calloc(count, sizeof(*children));
    HRESULT hr = E_FAIL;
    if (!parent || !items || !children) goto done;
    for (int i = 0; i < count; ++i) {
        items[i] = ILCreateFromPathW(paths);
        if (!items[i]) goto done;
        children[i] = ILFindLastID(items[i]);
        paths += wcslen(paths) + 1;
    }
    if (drag) {
        IDataObject *data = NULL;
        hr = SHCreateDataObject(parent, count, children, NULL, &IID_IDataObject, (void **)&data);
        if (SUCCEEDED(hr)) {
            HWND window = GetActiveWindow();
            DWORD effect;
            ReleaseCapture();
            hr = SHDoDragDrop(window, data, NULL, DROPEFFECT_COPY, &effect);
            IDataObject_Release(data);
        }
    } else {
        hr = SHOpenFolderAndSelectItems(parent, count, children, 0);
    }
done:
    if (items) for (int i = 0; i < count; ++i) CoTaskMemFree(items[i]);
    CoTaskMemFree(parent);
    free(items);
    free(children);
    return hr;
}

// Veto permanent removal even when the drive or the item cannot be recycled.
// The sink has static lifetime and no mutable state.
typedef IFileOperationProgressSink Sink;
static HRESULT WINAPI query(Sink *self, REFIID iid, void **out) {
    *out = NULL;
    if (!IsEqualIID(iid, &IID_IUnknown) && !IsEqualIID(iid, &IID_IFileOperationProgressSink))
        return E_NOINTERFACE;
    *out = self;
    return S_OK;
}
static ULONG WINAPI retain(Sink *self) { return 2; }
static ULONG WINAPI release(Sink *self) { return 1; }
static HRESULT WINAPI ok(Sink *self) { return S_OK; }
static HRESULT WINAPI finish(Sink *self, HRESULT hr) { return S_OK; }
static HRESULT WINAPI progress(Sink *self, UINT total, UINT done) { return S_OK; }
static HRESULT WINAPI preName(Sink *self, DWORD f, IShellItem *i, LPCWSTR name) { return S_OK; }
static HRESULT WINAPI postName(Sink *self, DWORD f, IShellItem *i, LPCWSTR name,
                               HRESULT hr, IShellItem *to) { return S_OK; }
static HRESULT WINAPI preTransfer(Sink *self, DWORD f, IShellItem *i, IShellItem *d,
                                  LPCWSTR name) { return S_OK; }
static HRESULT WINAPI postTransfer(Sink *self, DWORD f, IShellItem *i, IShellItem *d,
                                   LPCWSTR name, HRESULT hr, IShellItem *to) { return S_OK; }
static HRESULT WINAPI postNew(Sink *self, DWORD f, IShellItem *i, LPCWSTR name,
                              LPCWSTR src, DWORD attrs, HRESULT hr, IShellItem *to) { return S_OK; }
static HRESULT WINAPI preDelete(Sink *self, DWORD flags, IShellItem *item) {
    return (flags & TSF_DELETE_RECYCLE_IF_POSSIBLE) ? S_OK : E_ABORT;
}
static HRESULT WINAPI postDelete(Sink *self, DWORD f, IShellItem *i, HRESULT hr,
                                 IShellItem *to) { return hr; }
static IFileOperationProgressSinkVtbl callbacks = {
    query, retain, release, ok, finish, preName, postName, preTransfer, postTransfer,
    preTransfer, postTransfer, preDelete, postDelete, preName, postNew, progress, ok, ok, ok
};
static Sink recycleOnly = { &callbacks };

HRESULT floppyRecycle(const WCHAR *path) {
    // File mutations run on Floppy's worker thread, outside the UI apartment.
    HRESULT hr = CoInitializeEx(NULL, COINIT_APARTMENTTHREADED);
    if (FAILED(hr)) return hr;
    IFileOperation *op = NULL;
    IShellItem *item = NULL;
    hr = CoCreateInstance(&CLSID_FileOperation, NULL, CLSCTX_INPROC_SERVER,
                          &IID_IFileOperation, (void **)&op);
    if (SUCCEEDED(hr))
        hr = IFileOperation_SetOperationFlags(op, FOFX_RECYCLEONDELETE | FOF_ALLOWUNDO |
             FOFX_EARLYFAILURE | FOF_NOERRORUI | FOF_SILENT | FOF_NOCONFIRMATION);
    if (SUCCEEDED(hr))
        hr = SHCreateItemFromParsingName(path, NULL, &IID_IShellItem, (void **)&item);
    if (SUCCEEDED(hr)) hr = IFileOperation_DeleteItem(op, item, &recycleOnly);
    if (SUCCEEDED(hr)) hr = IFileOperation_PerformOperations(op);
    BOOL aborted = FALSE;
    if (SUCCEEDED(hr)) hr = IFileOperation_GetAnyOperationsAborted(op, &aborted);
    if (item) IShellItem_Release(item);
    if (op) IFileOperation_Release(op);
    CoUninitialize();
    return aborted ? E_ABORT : hr;
}
