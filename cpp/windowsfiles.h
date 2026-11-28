// SPDX-License-Identifier: Apache-2.0
#pragma once
#ifdef _WIN32
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <vector>

// XP-compatible owner-only DACL, installed at creation rather than chmod after
// writing. The caller supplies an unpredictable sibling temporary filename.
static bool writePrivateWindowsFile(const wchar_t *path,const wchar_t *temporary,
                                    const char *bytes,DWORD size){
 HANDLE token=0;
 if(!OpenProcessToken(GetCurrentProcess(),TOKEN_QUERY,&token))return false;
 DWORD needed=0;
 GetTokenInformation(token,TokenUser,0,0,&needed);
 if(!needed||needed>65536){CloseHandle(token);return false;}
 std::vector<BYTE> user(needed);
 bool ok=GetTokenInformation(token,TokenUser,&user[0],needed,&needed)!=FALSE;
 CloseHandle(token);if(!ok)return false;
 PSID sid=reinterpret_cast<TOKEN_USER*>(&user[0])->User.Sid;
 if(!IsValidSid(sid))return false;
 DWORD aclSize=sizeof(ACL)+sizeof(ACCESS_ALLOWED_ACE)-sizeof(DWORD)+GetLengthSid(sid);
 std::vector<BYTE> storage(aclSize);
 PACL acl=reinterpret_cast<PACL>(&storage[0]);
 SECURITY_DESCRIPTOR descriptor;
 if(!InitializeAcl(acl,aclSize,ACL_REVISION)||
    !AddAccessAllowedAce(acl,ACL_REVISION,FILE_ALL_ACCESS,sid)||
    !InitializeSecurityDescriptor(&descriptor,SECURITY_DESCRIPTOR_REVISION)||
    !SetSecurityDescriptorDacl(&descriptor,TRUE,acl,FALSE)||
    !SetSecurityDescriptorControl(&descriptor,SE_DACL_PROTECTED,SE_DACL_PROTECTED))return false;
 SECURITY_ATTRIBUTES attributes={sizeof(SECURITY_ATTRIBUTES),&descriptor,FALSE};
 HANDLE file=CreateFileW(temporary,GENERIC_WRITE,0,&attributes,CREATE_NEW,FILE_ATTRIBUTE_NORMAL,0);
 if(file==INVALID_HANDLE_VALUE)return false;
 DWORD written=0;
 ok=WriteFile(file,bytes,size,&written,0)!=FALSE&&written==size;
 if(ok)ok=FlushFileBuffers(file)!=FALSE;
 if(!CloseHandle(file))ok=false;
 if(ok)ok=MoveFileExW(temporary,path,MOVEFILE_REPLACE_EXISTING|MOVEFILE_WRITE_THROUGH)!=FALSE;
 if(!ok)DeleteFileW(temporary);
 return ok;
}
#endif
