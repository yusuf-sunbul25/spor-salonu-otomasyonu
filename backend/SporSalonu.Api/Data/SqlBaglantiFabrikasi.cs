using System.Data;
using Microsoft.Data.SqlClient;

namespace SporSalonu.Api.Data;

/// <summary>
/// Her istek için yeni bir SQL Server bağlantısı üretir.
/// Bağlantı havuzu (connection pooling) Microsoft.Data.SqlClient tarafından yönetilir.
/// </summary>
public interface ISqlBaglantiFabrikasi
{
    IDbConnection Olustur();
}

public class SqlBaglantiFabrikasi : ISqlBaglantiFabrikasi
{
    private readonly string _baglantiCumlesi;

    public SqlBaglantiFabrikasi(IConfiguration config)
    {
        _baglantiCumlesi = config.GetConnectionString("SporSalonuDB")
            ?? throw new InvalidOperationException("ConnectionStrings:SporSalonuDB tanımlı değil.");
    }

    public IDbConnection Olustur() => new SqlConnection(_baglantiCumlesi);
}
