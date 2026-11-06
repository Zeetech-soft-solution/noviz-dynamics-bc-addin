namespace Zeetech.NovizAI;

using System.Security.AccessControl;

/// <summary>
/// Every user with Business Central's basic permissions (D365 BASIC, part of
/// every full user's licence) can open Noviz AI without an administrator
/// assigning a permission set per user. What the agent can read or change is
/// still limited by that user's own Business Central permissions.
/// </summary>
permissionsetextension 73725075 "NVZ Noviz AI Basic" extends "D365 BASIC"
{
    IncludedPermissionSets = "NVZ Noviz AI - User";
}
