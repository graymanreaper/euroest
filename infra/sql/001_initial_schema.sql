-- ============================================================
-- EuroEst — Initial schema
-- Target: Azure SQL Database (SQL Server 2019+ compatible)
-- Source: EstimateDB_be2006.mdb (Access) — see docs/SCHEMA.md
-- ============================================================
-- Idempotent-ish: run against an empty DB. Wipes prior objects
-- of the same names first for safe re-runs during dev.
-- ============================================================

SET NOCOUNT ON;
SET XACT_ABORT ON;

BEGIN TRANSACTION;

-- ------------------------------------------------------------
-- Drop existing objects (safe re-run on dev)
-- ------------------------------------------------------------
IF OBJECT_ID('dbo.vw_TariffSectionTree', 'V')  IS NOT NULL DROP VIEW dbo.vw_TariffSectionTree;
IF OBJECT_ID('dbo.EstPhotos', 'U')             IS NOT NULL DROP TABLE dbo.EstPhotos;
IF OBJECT_ID('dbo.EstDetails', 'U')            IS NOT NULL DROP TABLE dbo.EstDetails;
IF OBJECT_ID('dbo.Estimates', 'U')             IS NOT NULL DROP TABLE dbo.Estimates;
IF OBJECT_ID('dbo.CustomerDepotRates', 'U')    IS NOT NULL DROP TABLE dbo.CustomerDepotRates;
IF OBJECT_ID('dbo.CustomerPrices', 'U')        IS NOT NULL DROP TABLE dbo.CustomerPrices;
IF OBJECT_ID('dbo.TariffPrices', 'U')          IS NOT NULL DROP TABLE dbo.TariffPrices;
IF OBJECT_ID('dbo.TariffItems', 'U')           IS NOT NULL DROP TABLE dbo.TariffItems;
IF OBJECT_ID('dbo.TariffSections', 'U')        IS NOT NULL DROP TABLE dbo.TariffSections;
IF OBJECT_ID('dbo.DepotLocations', 'U')        IS NOT NULL DROP TABLE dbo.DepotLocations;
IF OBJECT_ID('dbo.DepotCompanies', 'U')        IS NOT NULL DROP TABLE dbo.DepotCompanies;
IF OBJECT_ID('dbo.Customers', 'U')             IS NOT NULL DROP TABLE dbo.Customers;
IF OBJECT_ID('dbo.Settings', 'U')              IS NOT NULL DROP TABLE dbo.Settings;

-- ------------------------------------------------------------
-- Settings (was: Constants)
-- ------------------------------------------------------------
CREATE TABLE dbo.Settings (
    SettingKey       INT IDENTITY(1,1) NOT NULL,
    Name             NVARCHAR(50)      NOT NULL,
    Value            NVARCHAR(250)     NULL,
    CreatedAt        DATETIME2(0)      NOT NULL CONSTRAINT DF_Settings_CreatedAt  DEFAULT SYSUTCDATETIME(),
    CreatedBy        NVARCHAR(100)     NULL,
    ModifiedAt       DATETIME2(0)      NOT NULL CONSTRAINT DF_Settings_ModifiedAt DEFAULT SYSUTCDATETIME(),
    ModifiedBy       NVARCHAR(100)     NULL,
    CONSTRAINT PK_Settings PRIMARY KEY CLUSTERED (SettingKey),
    CONSTRAINT UQ_Settings_Name UNIQUE (Name)
);

-- ------------------------------------------------------------
-- Customers
-- ------------------------------------------------------------
CREATE TABLE dbo.Customers (
    CustomerKey       INT IDENTITY(1,1) NOT NULL,
    CustomerName      NVARCHAR(100)     NOT NULL,
    CustomerAddress1  NVARCHAR(100)     NULL,
    CustomerAddress2  NVARCHAR(100)     NULL,
    CustomerAddress3  NVARCHAR(100)     NULL,
    CustomerEmail     NVARCHAR(100)     NULL,
    CreatedAt         DATETIME2(0)      NOT NULL CONSTRAINT DF_Customers_CreatedAt  DEFAULT SYSUTCDATETIME(),
    CreatedBy         NVARCHAR(100)     NULL,
    ModifiedAt        DATETIME2(0)      NOT NULL CONSTRAINT DF_Customers_ModifiedAt DEFAULT SYSUTCDATETIME(),
    ModifiedBy        NVARCHAR(100)     NULL,
    CONSTRAINT PK_Customers PRIMARY KEY CLUSTERED (CustomerKey)
);
CREATE INDEX IX_Customers_CustomerName ON dbo.Customers (CustomerName);

-- ------------------------------------------------------------
-- DepotCompanies
-- ------------------------------------------------------------
CREATE TABLE dbo.DepotCompanies (
    DepotCompanyKey   INT IDENTITY(1,1) NOT NULL,
    DepotCompanyName  NVARCHAR(50)      NOT NULL,
    CreatedAt         DATETIME2(0)      NOT NULL CONSTRAINT DF_DepotCompanies_CreatedAt  DEFAULT SYSUTCDATETIME(),
    CreatedBy         NVARCHAR(100)     NULL,
    ModifiedAt        DATETIME2(0)      NOT NULL CONSTRAINT DF_DepotCompanies_ModifiedAt DEFAULT SYSUTCDATETIME(),
    ModifiedBy        NVARCHAR(100)     NULL,
    CONSTRAINT PK_DepotCompanies PRIMARY KEY CLUSTERED (DepotCompanyKey)
);
CREATE INDEX IX_DepotCompanies_Name ON dbo.DepotCompanies (DepotCompanyName);

-- ------------------------------------------------------------
-- DepotLocations
-- ------------------------------------------------------------
CREATE TABLE dbo.DepotLocations (
    DepotLocationKey  INT IDENTITY(1,1) NOT NULL,
    DepotLocationCode NVARCHAR(10)      NULL,
    DepotLocationName NVARCHAR(50)      NOT NULL,
    DepotCompanyKey   INT               NOT NULL,
    DepotAddress1     NVARCHAR(50)      NULL,
    DepotAddress2     NVARCHAR(50)      NULL,
    DepotAddress3     NVARCHAR(50)      NULL,
    DepotAddress4     NVARCHAR(50)      NULL,
    DepotTel          NVARCHAR(50)      NULL,
    DepotFax          NVARCHAR(50)      NULL,
    DepotCell         NVARCHAR(50)      NULL,
    DepotEmail        NVARCHAR(50)      NULL,
    DepotWebSite      NVARCHAR(50)      NULL,
    HourlyRate        MONEY             NOT NULL CONSTRAINT DF_DepotLocations_HourlyRate       DEFAULT 0,
    TariffsPopulated  BIT               NOT NULL CONSTRAINT DF_DepotLocations_TariffsPopulated DEFAULT 0,
    CreatedAt         DATETIME2(0)      NOT NULL CONSTRAINT DF_DepotLocations_CreatedAt  DEFAULT SYSUTCDATETIME(),
    CreatedBy         NVARCHAR(100)     NULL,
    ModifiedAt        DATETIME2(0)      NOT NULL CONSTRAINT DF_DepotLocations_ModifiedAt DEFAULT SYSUTCDATETIME(),
    ModifiedBy        NVARCHAR(100)     NULL,
    CONSTRAINT PK_DepotLocations PRIMARY KEY CLUSTERED (DepotLocationKey),
    CONSTRAINT FK_DepotLocations_DepotCompanies
        FOREIGN KEY (DepotCompanyKey) REFERENCES dbo.DepotCompanies (DepotCompanyKey)
);
CREATE INDEX IX_DepotLocations_Code           ON dbo.DepotLocations (DepotLocationCode);
CREATE INDEX IX_DepotLocations_CompanyKey     ON dbo.DepotLocations (DepotCompanyKey);

-- ------------------------------------------------------------
-- TariffSections (hierarchical, adjacency list; ParentSectionKey=0 => root)
-- ------------------------------------------------------------
CREATE TABLE dbo.TariffSections (
    SectionKey        INT IDENTITY(1,1) NOT NULL,
    SectionName       NVARCHAR(255)     NOT NULL,
    ParentSectionKey  INT               NOT NULL CONSTRAINT DF_TariffSections_ParentSectionKey DEFAULT 0,
    SectionOrder      REAL              NOT NULL CONSTRAINT DF_TariffSections_SectionOrder     DEFAULT 0,
    CreatedAt         DATETIME2(0)      NOT NULL CONSTRAINT DF_TariffSections_CreatedAt  DEFAULT SYSUTCDATETIME(),
    CreatedBy         NVARCHAR(100)     NULL,
    ModifiedAt        DATETIME2(0)      NOT NULL CONSTRAINT DF_TariffSections_ModifiedAt DEFAULT SYSUTCDATETIME(),
    ModifiedBy        NVARCHAR(100)     NULL,
    CONSTRAINT PK_TariffSections PRIMARY KEY CLUSTERED (SectionKey)
);
CREATE INDEX IX_TariffSections_Parent_Order ON dbo.TariffSections (ParentSectionKey, SectionOrder);

-- Note: no FK on ParentSectionKey → SectionKey because value 0 (root) is a sentinel, not a real row.
-- The application layer enforces that non-zero parents exist.

-- ------------------------------------------------------------
-- TariffItems
-- ------------------------------------------------------------
CREATE TABLE dbo.TariffItems (
    TariffItemKey      INT IDENTITY(1,1) NOT NULL,
    TariffItemCode     NVARCHAR(10)      NOT NULL,
    TariffItemDescrip  NVARCHAR(250)     NOT NULL,
    SectionKey         INT               NOT NULL,
    TariffOrder        INT               NOT NULL CONSTRAINT DF_TariffItems_TariffOrder      DEFAULT 0,
    DefaultEuroPerc    REAL              NOT NULL CONSTRAINT DF_TariffItems_DefaultEuroPerc  DEFAULT 0,
    PrivateTariffItem  BIT               NOT NULL CONSTRAINT DF_TariffItems_PrivateTariffItem DEFAULT 0,
    CreatedAt          DATETIME2(0)      NOT NULL CONSTRAINT DF_TariffItems_CreatedAt   DEFAULT SYSUTCDATETIME(),
    CreatedBy          NVARCHAR(100)     NULL,
    ModifiedAt         DATETIME2(0)      NOT NULL CONSTRAINT DF_TariffItems_ModifiedAt  DEFAULT SYSUTCDATETIME(),
    ModifiedBy         NVARCHAR(100)     NULL,
    CONSTRAINT PK_TariffItems PRIMARY KEY CLUSTERED (TariffItemKey),
    CONSTRAINT UQ_TariffItems_Code UNIQUE (TariffItemCode),
    CONSTRAINT FK_TariffItems_TariffSections
        FOREIGN KEY (SectionKey) REFERENCES dbo.TariffSections (SectionKey)
);
CREATE INDEX IX_TariffItems_Section_Order ON dbo.TariffItems (SectionKey, TariffOrder);

-- ------------------------------------------------------------
-- TariffPrices
-- ------------------------------------------------------------
CREATE TABLE dbo.TariffPrices (
    TariffPriceKey    INT IDENTITY(1,1) NOT NULL,
    DepotLocationKey  INT               NOT NULL,
    TariffItemKey     INT               NOT NULL,
    LaborHours        REAL              NOT NULL CONSTRAINT DF_TariffPrices_LaborHours   DEFAULT 0,
    LaborAmt          MONEY             NOT NULL CONSTRAINT DF_TariffPrices_LaborAmt     DEFAULT 0,
    MaterialAmt       MONEY             NOT NULL CONSTRAINT DF_TariffPrices_MaterialAmt  DEFAULT 0,
    FlatAmt           MONEY             NOT NULL CONSTRAINT DF_TariffPrices_FlatAmt      DEFAULT 0,
    AutoFlag          BIT               NOT NULL CONSTRAINT DF_TariffPrices_AutoFlag     DEFAULT 0,
    FlagDescrip       NVARCHAR(50)      NULL,
    CreatedAt         DATETIME2(0)      NOT NULL CONSTRAINT DF_TariffPrices_CreatedAt   DEFAULT SYSUTCDATETIME(),
    CreatedBy         NVARCHAR(100)     NULL,
    ModifiedAt        DATETIME2(0)      NOT NULL CONSTRAINT DF_TariffPrices_ModifiedAt  DEFAULT SYSUTCDATETIME(),
    ModifiedBy        NVARCHAR(100)     NULL,
    CONSTRAINT PK_TariffPrices PRIMARY KEY CLUSTERED (TariffPriceKey),
    CONSTRAINT UQ_TariffPrices_Depot_Item UNIQUE (DepotLocationKey, TariffItemKey),
    CONSTRAINT FK_TariffPrices_DepotLocations
        FOREIGN KEY (DepotLocationKey) REFERENCES dbo.DepotLocations (DepotLocationKey),
    CONSTRAINT FK_TariffPrices_TariffItems
        FOREIGN KEY (TariffItemKey) REFERENCES dbo.TariffItems (TariffItemKey)
);

-- ------------------------------------------------------------
-- CustomerPrices
-- ------------------------------------------------------------
CREATE TABLE dbo.CustomerPrices (
    CustomerPriceKey     INT IDENTITY(1,1) NOT NULL,
    CustomerKey          INT               NOT NULL,
    CustDepotLocationKey INT               NOT NULL,
    CustTariffItemKey    INT               NOT NULL,
    CustLaborHours       REAL              NOT NULL CONSTRAINT DF_CustomerPrices_CustLaborHours  DEFAULT 0,
    CustMaterialAmt      MONEY             NOT NULL CONSTRAINT DF_CustomerPrices_CustMaterialAmt DEFAULT 0,
    CustFlatAmt          MONEY             NOT NULL CONSTRAINT DF_CustomerPrices_CustFlatAmt     DEFAULT 0,
    CreatedAt            DATETIME2(0)      NOT NULL CONSTRAINT DF_CustomerPrices_CreatedAt   DEFAULT SYSUTCDATETIME(),
    CreatedBy            NVARCHAR(100)     NULL,
    ModifiedAt           DATETIME2(0)      NOT NULL CONSTRAINT DF_CustomerPrices_ModifiedAt  DEFAULT SYSUTCDATETIME(),
    ModifiedBy           NVARCHAR(100)     NULL,
    CONSTRAINT PK_CustomerPrices PRIMARY KEY CLUSTERED (CustomerPriceKey),
    CONSTRAINT UQ_CustomerPrices_Cust_Depot_Item UNIQUE (CustomerKey, CustDepotLocationKey, CustTariffItemKey),
    CONSTRAINT FK_CustomerPrices_Customers
        FOREIGN KEY (CustomerKey) REFERENCES dbo.Customers (CustomerKey),
    CONSTRAINT FK_CustomerPrices_DepotLocations
        FOREIGN KEY (CustDepotLocationKey) REFERENCES dbo.DepotLocations (DepotLocationKey),
    CONSTRAINT FK_CustomerPrices_TariffItems
        FOREIGN KEY (CustTariffItemKey) REFERENCES dbo.TariffItems (TariffItemKey)
);

-- ------------------------------------------------------------
-- CustomerDepotRates (was: DepotCustomerPriceList)
-- ------------------------------------------------------------
CREATE TABLE dbo.CustomerDepotRates (
    CustomerDepotRateKey INT IDENTITY(1,1) NOT NULL,
    CustomerKey          INT               NOT NULL,
    DepotLocationKey     INT               NOT NULL,
    CustomerHourlyRate   MONEY             NOT NULL CONSTRAINT DF_CustomerDepotRates_HourlyRate DEFAULT 0,
    CreatedAt            DATETIME2(0)      NOT NULL CONSTRAINT DF_CustomerDepotRates_CreatedAt  DEFAULT SYSUTCDATETIME(),
    CreatedBy            NVARCHAR(100)     NULL,
    ModifiedAt           DATETIME2(0)      NOT NULL CONSTRAINT DF_CustomerDepotRates_ModifiedAt DEFAULT SYSUTCDATETIME(),
    ModifiedBy           NVARCHAR(100)     NULL,
    CONSTRAINT PK_CustomerDepotRates PRIMARY KEY CLUSTERED (CustomerDepotRateKey),
    CONSTRAINT UQ_CustomerDepotRates_Cust_Depot UNIQUE (CustomerKey, DepotLocationKey),
    CONSTRAINT FK_CustomerDepotRates_Customers
        FOREIGN KEY (CustomerKey) REFERENCES dbo.Customers (CustomerKey),
    CONSTRAINT FK_CustomerDepotRates_DepotLocations
        FOREIGN KEY (DepotLocationKey) REFERENCES dbo.DepotLocations (DepotLocationKey)
);

-- ------------------------------------------------------------
-- Estimates
-- ------------------------------------------------------------
CREATE TABLE dbo.Estimates (
    EstimateKey       INT IDENTITY(1,1) NOT NULL,
    CustomerKey       INT               NULL,
    DepotCompanyKey   INT               NULL,
    DepotLocationKey  INT               NULL,
    ContainerID       NVARCHAR(20)      NULL,
    ContainerIDStd    NVARCHAR(11)      NULL,
    AdonixEstNum      NVARCHAR(50)      NULL,
    InterchangeNum   NVARCHAR(10)      NULL,
    [Type]            NVARCHAR(50)      NULL,
    DateIn            DATETIME2(0)      NULL,
    DateEst           DATETIME2(0)      NULL,
    ReferIn           NVARCHAR(50)      NULL,
    LastProduct       NVARCHAR(100)     NULL,
    DateMfr           DATETIME2(0)      NULL,
    DateLastTest      DATETIME2(0)      NULL,
    DateLast25Test    DATETIME2(0)      NULL,
    DateLast5Test     DATETIME2(0)      NULL,
    DateCSC           DATETIME2(0)      NULL,
    DateClean         DATETIME2(0)      NULL,
    DateEstApproved   DATETIME2(0)      NULL,
    DateCustApproved  DATETIME2(0)      NULL,
    EstHourlyRate     MONEY             NOT NULL CONSTRAINT DF_Estimates_EstHourlyRate DEFAULT 0,
    Locked            BIT               NOT NULL CONSTRAINT DF_Estimates_Locked        DEFAULT 0,
    LockedAt          DATETIME2(0)      NULL,
    LockedBy          NVARCHAR(100)     NULL,
    Comments          NVARCHAR(MAX)     NULL,
    Status            NVARCHAR(50)      NULL,
    ImporterUsername  NVARCHAR(255)     NULL,
    IsDeleted         BIT               NOT NULL CONSTRAINT DF_Estimates_IsDeleted DEFAULT 0,
    RowVersion        ROWVERSION        NOT NULL,
    CreatedAt         DATETIME2(0)      NOT NULL CONSTRAINT DF_Estimates_CreatedAt  DEFAULT SYSUTCDATETIME(),
    CreatedBy         NVARCHAR(100)     NULL,
    ModifiedAt        DATETIME2(0)      NOT NULL CONSTRAINT DF_Estimates_ModifiedAt DEFAULT SYSUTCDATETIME(),
    ModifiedBy        NVARCHAR(100)     NULL,
    CONSTRAINT PK_Estimates PRIMARY KEY CLUSTERED (EstimateKey),
    CONSTRAINT CK_Estimates_Status CHECK (
        Status IS NULL OR Status IN ('In-Service', 'Off-Hire', 'Repairs')
    ),
    CONSTRAINT FK_Estimates_Customers
        FOREIGN KEY (CustomerKey) REFERENCES dbo.Customers (CustomerKey),
    CONSTRAINT FK_Estimates_DepotCompanies
        FOREIGN KEY (DepotCompanyKey) REFERENCES dbo.DepotCompanies (DepotCompanyKey),
    CONSTRAINT FK_Estimates_DepotLocations
        FOREIGN KEY (DepotLocationKey) REFERENCES dbo.DepotLocations (DepotLocationKey)
);
CREATE INDEX IX_Estimates_DateEst                   ON dbo.Estimates (DateEst);
CREATE INDEX IX_Estimates_ContainerIDStd            ON dbo.Estimates (ContainerIDStd);
CREATE INDEX IX_Estimates_CustomerKey_DateEst       ON dbo.Estimates (CustomerKey, DateEst);
CREATE INDEX IX_Estimates_DepotLocationKey_DateEst  ON dbo.Estimates (DepotLocationKey, DateEst);
CREATE INDEX IX_Estimates_Active                    ON dbo.Estimates (EstimateKey) WHERE IsDeleted = 0;

-- ------------------------------------------------------------
-- EstDetails (was: EstDetail)
-- ------------------------------------------------------------
CREATE TABLE dbo.EstDetails (
    EstimateDetailKey     INT IDENTITY(1,1) NOT NULL,
    EstimateKey           INT               NOT NULL,
    EstDetailCode         NVARCHAR(10)      NULL,
    EstDetailDescrip      NVARCHAR(200)     NULL,
    EstDetailQty          REAL              NOT NULL CONSTRAINT DF_EstDetails_Qty        DEFAULT 1,
    EstDetailLaborHours   REAL              NOT NULL CONSTRAINT DF_EstDetails_LaborHours DEFAULT 0,
    EstDetailLaborAmt     MONEY             NOT NULL CONSTRAINT DF_EstDetails_LaborAmt   DEFAULT 0,
    EstDetailMaterialAmt  MONEY             NOT NULL CONSTRAINT DF_EstDetails_MaterialAmt DEFAULT 0,
    EstDetailFlatAmt      MONEY             NOT NULL CONSTRAINT DF_EstDetails_FlatAmt    DEFAULT 0,
    EstDetailEuroPerc     REAL              NOT NULL CONSTRAINT DF_EstDetails_EuroPerc   DEFAULT 0,
    EstDetailInsPerc      REAL              NOT NULL CONSTRAINT DF_EstDetails_InsPerc    DEFAULT 0,
    EstDetailReason       NVARCHAR(100)     NULL,
    EstDetailLocation     NVARCHAR(100)     NULL,
    ExceptionStatus       TINYINT           NOT NULL CONSTRAINT DF_EstDetails_ExceptionStatus DEFAULT 0,
    EstDetailChangeFlag   BIT               NOT NULL CONSTRAINT DF_EstDetails_ChangeFlag DEFAULT 0,
    EstDetailVoid         BIT               NOT NULL CONSTRAINT DF_EstDetails_Void       DEFAULT 0,
    CustomerEstOnly       BIT               NOT NULL CONSTRAINT DF_EstDetails_CustomerEstOnly DEFAULT 0,
    RowVersion            ROWVERSION        NOT NULL,
    CreatedAt             DATETIME2(0)      NOT NULL CONSTRAINT DF_EstDetails_CreatedAt  DEFAULT SYSUTCDATETIME(),
    CreatedBy             NVARCHAR(100)     NULL,
    ModifiedAt            DATETIME2(0)      NOT NULL CONSTRAINT DF_EstDetails_ModifiedAt DEFAULT SYSUTCDATETIME(),
    ModifiedBy            NVARCHAR(100)     NULL,
    CONSTRAINT PK_EstDetails PRIMARY KEY CLUSTERED (EstimateDetailKey),
    CONSTRAINT FK_EstDetails_Estimates
        FOREIGN KEY (EstimateKey) REFERENCES dbo.Estimates (EstimateKey)
        ON DELETE CASCADE,
    CONSTRAINT CK_EstDetails_ExceptionStatus CHECK (ExceptionStatus BETWEEN 0 AND 3),
    CONSTRAINT CK_EstDetails_Percentages CHECK (
        EstDetailEuroPerc >= 0 AND EstDetailEuroPerc <= 1
        AND EstDetailInsPerc >= 0 AND EstDetailInsPerc <= 1
        AND (EstDetailEuroPerc + EstDetailInsPerc) <= 1.0001  -- tiny float tolerance
    )
);
CREATE INDEX IX_EstDetails_EstimateKey       ON dbo.EstDetails (EstimateKey);
CREATE INDEX IX_EstDetails_EstDetailCode     ON dbo.EstDetails (EstDetailCode);
CREATE INDEX IX_EstDetails_OpenExceptions    ON dbo.EstDetails (EstimateKey) WHERE ExceptionStatus = 2;

-- ------------------------------------------------------------
-- EstPhotos
-- ------------------------------------------------------------
CREATE TABLE dbo.EstPhotos (
    EstPhotoKey     INT IDENTITY(1,1) NOT NULL,
    EstimateKey     INT               NOT NULL,
    PhotoLocation   NVARCHAR(250)     NULL,   -- legacy SMB path (for archived HTML compat)
    PhotoFileName   NVARCHAR(50)      NULL,
    PhotoName       NVARCHAR(100)     NULL,
    PhotoDate       DATETIME2(0)      NULL,
    BlobContainer   NVARCHAR(63)      NULL,   -- e.g. 'photos'
    BlobPath        NVARCHAR(500)     NULL,   -- e.g. 'CCRU/CCRU 191194/CCRU 191194 20041013__25/foo.jpg'
    Sha256          CHAR(64)          NULL,
    SizeBytes       BIGINT            NULL,
    ContentType     NVARCHAR(100)     NULL,
    CreatedAt       DATETIME2(0)      NOT NULL CONSTRAINT DF_EstPhotos_CreatedAt  DEFAULT SYSUTCDATETIME(),
    CreatedBy       NVARCHAR(100)     NULL,
    ModifiedAt      DATETIME2(0)      NOT NULL CONSTRAINT DF_EstPhotos_ModifiedAt DEFAULT SYSUTCDATETIME(),
    ModifiedBy      NVARCHAR(100)     NULL,
    CONSTRAINT PK_EstPhotos PRIMARY KEY CLUSTERED (EstPhotoKey),
    CONSTRAINT FK_EstPhotos_Estimates
        FOREIGN KEY (EstimateKey) REFERENCES dbo.Estimates (EstimateKey)
        ON DELETE CASCADE
);
CREATE INDEX IX_EstPhotos_EstimateKey ON dbo.EstPhotos (EstimateKey);

-- ------------------------------------------------------------
-- Views
-- ------------------------------------------------------------
GO

CREATE OR ALTER VIEW dbo.vw_TariffSectionTree AS
WITH Tree AS (
    SELECT
        SectionKey,
        ParentSectionKey,
        SectionKey AS RootKey,
        CAST(0 AS INT) AS Depth,
        CAST(RIGHT('000000' + CAST(SectionKey AS VARCHAR(6)), 6) AS VARCHAR(4000)) AS SortPath
    FROM dbo.TariffSections
    WHERE ParentSectionKey = 0
    UNION ALL
    SELECT
        s.SectionKey,
        s.ParentSectionKey,
        t.RootKey,
        t.Depth + 1,
        t.SortPath + '/' + RIGHT('000000' + CAST(s.SectionKey AS VARCHAR(6)), 6)
    FROM dbo.TariffSections s
    INNER JOIN Tree t ON s.ParentSectionKey = t.SectionKey
)
SELECT SectionKey, ParentSectionKey, RootKey, Depth, SortPath FROM Tree;

GO

-- ------------------------------------------------------------
-- Seed the known Settings (from data-inbox/Constants.csv)
-- ------------------------------------------------------------
INSERT INTO dbo.Settings (Name, Value) VALUES
    ('FileDirectory',    'T:\EstFiles'),
    ('UnclassifiedKey',  '401'),
    ('FileDeletedDir',   'T:\EstFiles\DeletedFiles'),
    ('ImportDir',        'T:\ImportDefault\New'),
    ('ArchiveImpDir',    'T:\ImportDefault\Archive');

COMMIT TRANSACTION;
GO

PRINT 'Schema created successfully.';
