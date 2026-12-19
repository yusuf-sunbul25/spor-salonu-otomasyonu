using System.IdentityModel.Tokens.Jwt;
using System.Security.Claims;
using System.Text;
using Microsoft.IdentityModel.Tokens;
using SporSalonu.Api.Models;

namespace SporSalonu.Api.Services;

public interface ITokenServisi
{
    GirisYaniti TokenUret(KullaniciBilgisi kullanici);
}

public class TokenServisi : ITokenServisi
{
    private readonly IConfiguration _config;

    public TokenServisi(IConfiguration config) => _config = config;

    public GirisYaniti TokenUret(KullaniciBilgisi k)
    {
        var anahtar = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(_config["Jwt:Key"]!));
        var bitis = DateTime.UtcNow.AddMinutes(_config.GetValue("Jwt:SureDakika", 480));

        var claims = new[]
        {
            new Claim(JwtRegisteredClaimNames.Sub, k.Id.ToString()),
            new Claim("role", k.Rol),
            new Claim("name", $"{k.Ad} {k.Soyad}"),
            new Claim(JwtRegisteredClaimNames.Email, k.Email),
            new Claim(JwtRegisteredClaimNames.Jti, Guid.NewGuid().ToString()),
        };

        var token = new JwtSecurityToken(
            issuer: _config["Jwt:Issuer"],
            audience: _config["Jwt:Audience"],
            claims: claims,
            expires: bitis,
            signingCredentials: new SigningCredentials(anahtar, SecurityAlgorithms.HmacSha256));

        return new GirisYaniti(new JwtSecurityTokenHandler().WriteToken(token), bitis, k);
    }
}
