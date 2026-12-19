using System.Text;
using Dapper;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.Mvc;
using Microsoft.IdentityModel.Tokens;
using Microsoft.OpenApi.Models;
using SporSalonu.Api.Data;
using SporSalonu.Api.Middleware;
using SporSalonu.Api.Services;

var builder = WebApplication.CreateBuilder(args);

// Dapper: SQL'deki snake_case sütunları (paket_adi) C# PascalCase özelliklere (PaketAdi) eşle
DefaultTypeMap.MatchNamesWithUnderscores = true;

// ---------------------------------------------------------------- Servisler
builder.Services.AddSingleton<ISqlBaglantiFabrikasi, SqlBaglantiFabrikasi>();
builder.Services.AddSingleton<ITokenServisi, TokenServisi>();

builder.Services.AddControllers()
    .AddJsonOptions(o => o.JsonSerializerOptions.Encoder =
        System.Text.Encodings.Web.JavaScriptEncoder.UnsafeRelaxedJsonEscaping) // Türkçe karakterler okunur kalsın
    .ConfigureApiBehaviorOptions(o =>
    {
        // Model doğrulama hatalarını da { hata: "..." } biçiminde döndür
        o.InvalidModelStateResponseFactory = ctx =>
        {
            var mesajlar = ctx.ModelState.Values.SelectMany(v => v.Errors)
                .Select(e => string.IsNullOrWhiteSpace(e.ErrorMessage) ? "Geçersiz veri." : e.ErrorMessage)
                .Distinct().ToList();
            return new BadRequestObjectResult(new
            {
                hata = string.Join(" ", mesajlar),
                durum = 400,
                alanlar = ctx.ModelState.Where(x => x.Value!.Errors.Count > 0)
                    .ToDictionary(x => x.Key, x => x.Value!.Errors.Select(e => e.ErrorMessage))
            });
        };
    });

// CORS: geliştirme ortamında her kaynaktan gelen isteğe izin ver (Vite: http://localhost:5173)
builder.Services.AddCors(o => o.AddPolicy("Gelistirme", p =>
    p.AllowAnyOrigin().AllowAnyHeader().AllowAnyMethod()));

// JWT kimlik doğrulama
builder.Services.AddAuthentication(JwtBearerDefaults.AuthenticationScheme)
    .AddJwtBearer(o =>
    {
        o.MapInboundClaims = false; // "role", "sub", "name" claim adları olduğu gibi kalsın
        o.TokenValidationParameters = new TokenValidationParameters
        {
            ValidateIssuer = true,
            ValidateAudience = true,
            ValidateLifetime = true,
            ValidateIssuerSigningKey = true,
            ValidIssuer = builder.Configuration["Jwt:Issuer"],
            ValidAudience = builder.Configuration["Jwt:Audience"],
            IssuerSigningKey = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(builder.Configuration["Jwt:Key"]!)),
            RoleClaimType = "role",
            NameClaimType = "name",
            ClockSkew = TimeSpan.FromMinutes(1)
        };
        // 401 / 403 yanıtlarını da Türkçe JSON olarak döndür
        o.Events = new JwtBearerEvents
        {
            OnChallenge = async ctx =>
            {
                ctx.HandleResponse();
                ctx.Response.StatusCode = 401;
                ctx.Response.ContentType = "application/json; charset=utf-8";
                await ctx.Response.WriteAsync("{\"hata\":\"Oturum açmanız gerekiyor veya oturumunuzun süresi doldu.\",\"durum\":401}");
            },
            OnForbidden = async ctx =>
            {
                ctx.Response.StatusCode = 403;
                ctx.Response.ContentType = "application/json; charset=utf-8";
                await ctx.Response.WriteAsync("{\"hata\":\"Bu işlem için yetkiniz yok.\",\"durum\":403}");
            }
        };
    });
builder.Services.AddAuthorization();

// Swagger (JWT "Authorize" butonu ile)
builder.Services.AddEndpointsApiExplorer();
builder.Services.AddSwaggerGen(c =>
{
    c.SwaggerDoc("v1", new OpenApiInfo { Title = "Spor Salonu Otomasyonu API", Version = "v1" });
    c.AddSecurityDefinition("Bearer", new OpenApiSecurityScheme
    {
        Name = "Authorization",
        Type = SecuritySchemeType.Http,
        Scheme = "bearer",
        BearerFormat = "JWT",
        In = ParameterLocation.Header,
        Description = "Login'den aldığınız token'ı yapıştırın."
    });
    c.AddSecurityRequirement(new OpenApiSecurityRequirement
    {
        {
            new OpenApiSecurityScheme { Reference = new OpenApiReference { Type = ReferenceType.SecurityScheme, Id = "Bearer" } },
            Array.Empty<string>()
        }
    });
});

var app = builder.Build();

// ---------------------------------------------------------------- Pipeline
app.UseCors("Gelistirme");                    // CORS önce: hata yanıtları da CORS başlığı taşısın
app.UseMiddleware<HataYonetimiMiddleware>();  // merkezi SQL / iş kuralı hata yönetimi

// Swagger ders sunumunda API'yi göstermek için Azure'da da açık
app.UseSwagger();
app.UseSwaggerUI();

// Azure kurulumunda derlenmiş React uygulaması wwwroot/ içine konur ve aynı adresten sunulur
app.UseDefaultFiles();
app.UseStaticFiles();

app.UseAuthentication();
app.UseAuthorization();
app.MapControllers();

var arayuzVar = File.Exists(Path.Combine(app.Environment.WebRootPath ?? "wwwroot", "index.html"));
if (arayuzVar)
    // React Router sayfaları (/yonetim, /uye ...) yenilendiğinde index.html dönsün; /api/* hariç
    app.MapFallbackToFile("{*yol:regex(^(?!api/).*$):nonfile}", "index.html");
else
    app.MapGet("/", () => Results.Redirect("/swagger")).ExcludeFromDescription();

// ---------------------------------------------------------------- Tek seferlik DB kurulumu (isteğe bağlı)
if (VeritabaniKurulumu.Etkin(app.Configuration))
{
    var dosya = Path.Combine(AppContext.BaseDirectory, "kurulum", "SporSalonuDB.sql");
    app.Lifetime.ApplicationStarted.Register(() => _ = Task.Run(() => VeritabaniKurulumu.CalistirAsync(
        app.Configuration.GetConnectionString("SporSalonuDB")!, dosya, app.Logger)));
    app.MapGet("/api/kurulum/rapor", () => Results.Text(
        $"DURUM: {VeritabaniKurulumu.Durum}\n\n{VeritabaniKurulumu.Rapor}", "text/plain; charset=utf-8"))
        .ExcludeFromDescription();
}

app.Run();
