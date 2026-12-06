#region

using Microsoft.AspNetCore.Mvc;
using TorrentCore.Contracts.Parameters;
using TorrentCore.Service.Application;

#endregion

namespace TorrentCore.Service.Controllers;

[ApiController]
[Route("api/parameters")]
[Produces("application/json")]
public sealed class ParametersController : ControllerBase
{
    /// <summary>The allowed-value lists the operator UIs offer (UI-001 A-01). Reads no database.</summary>
    [HttpGet("allowed-values")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(AllowedValuesDto))]
    public ActionResult<AllowedValuesDto> GetAllowedValues()
    {
        return Ok(AllowedValuesCatalog.Create());
    }
}
