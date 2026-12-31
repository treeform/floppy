#define _WIN32_WINNT 0x0a00
#define UNICODE
#define _UNICODE
#include <windows.h>
#include <shlobj.h>
#include <knownfolders.h>

int floppyKnownFolder(int index, WCHAR *buffer) {
    const KNOWNFOLDERID *folders[] = {
        &FOLDERID_Desktop, &FOLDERID_Documents, &FOLDERID_Downloads, &FOLDERID_Pictures
    };
    WCHAR *path = NULL;
    HRESULT hr = SHGetKnownFolderPath(folders[index], KF_FLAG_DONT_VERIFY, NULL, &path);
    if (SUCCEEDED(hr)) hr = lstrcpynW(buffer, path, 32768) ? S_OK : E_FAIL;
    CoTaskMemFree(path);
    return SUCCEEDED(hr);
}

int floppyPopMenu(HMENU menu) {
    POINT pt;
    GetCursorPos(&pt);
    int command = TrackPopupMenu(menu, TPM_RETURNCMD | TPM_RIGHTBUTTON,
                                 pt.x, pt.y, 0, GetActiveWindow(), NULL);
    DestroyMenu(menu);
    return command;
}

int floppyConfirm(const WCHAR *message) {
    return MessageBoxW(GetActiveWindow(), message, L"Floppy",
                       MB_ICONWARNING | MB_OKCANCEL | MB_DEFBUTTON2) == IDOK;
}

typedef struct {
    const WCHAR *title, *initial;
    WCHAR *answer;
} Prompt;

static HWND control(HWND dlg, const WCHAR *kind, const WCHAR *text, DWORD style,
                    int id, int x, int y, int w, int h) {
    RECT area = {x, y, w, h};
    MapDialogRect(dlg, &area);
    HWND child = CreateWindowExW(id == 100 ? WS_EX_CLIENTEDGE : 0, kind, text,
        WS_VISIBLE | WS_CHILD | WS_TABSTOP | style, area.left, area.top,
        area.right, area.bottom, dlg, (HMENU)(INT_PTR)id, GetModuleHandleW(NULL), NULL);
    SendMessageW(child, WM_SETFONT, SendMessageW(dlg, WM_GETFONT, 0, 0), FALSE);
    return child;
}

static INT_PTR CALLBACK promptProc(HWND dlg, UINT msg, WPARAM wp, LPARAM lp) {
    if (msg == WM_INITDIALOG) {
        Prompt *prompt = (Prompt *)lp;
        SetWindowLongPtrW(dlg, DWLP_USER, lp);
        SetWindowTextW(dlg, prompt->title);
        HWND edit = control(dlg, L"EDIT", prompt->initial, ES_AUTOHSCROLL, 100, 10, 10, 230, 16);
        control(dlg, L"BUTTON", L"OK", BS_DEFPUSHBUTTON, IDOK, 132, 36, 50, 16);
        control(dlg, L"BUTTON", L"Cancel", BS_PUSHBUTTON, IDCANCEL, 190, 36, 50, 16);
        SendMessageW(edit, EM_SETLIMITTEXT, 255, 0);
        SendMessageW(edit, EM_SETSEL, 0, -1);
        SetFocus(edit);
        return FALSE;
    }
    if (msg == WM_COMMAND) {
        if (LOWORD(wp) == IDOK) {
            Prompt *prompt = (Prompt *)GetWindowLongPtrW(dlg, DWLP_USER);
            if (GetDlgItemTextW(dlg, 100, prompt->answer, 256)) EndDialog(dlg, IDOK);
            return TRUE;
        }
        if (LOWORD(wp) == IDCANCEL) {
            EndDialog(dlg, IDCANCEL);
            return TRUE;
        }
    }
    return FALSE;
}

int floppyPrompt(const WCHAR *title, const WCHAR *initial, WCHAR *answer) {
    Prompt prompt = {title, initial, answer};
    // An empty dialog template keeps direct Nim builds independent of .rc files.
    struct {
        DLGTEMPLATE dlg;
        WORD menu, windowClass, caption, fontSize;
        WCHAR font[16];
    } layout = {
        {WS_POPUP | WS_CAPTION | WS_SYSMENU | DS_MODALFRAME | DS_SETFONT | DS_CENTER,
         0, 0, 0, 0, 250, 62},
        0, 0, 0, 9, L"Segoe UI"
    };
    return DialogBoxIndirectParamW(GetModuleHandleW(NULL), &layout.dlg,
               GetActiveWindow(), promptProc, (LPARAM)&prompt) == IDOK;
}
