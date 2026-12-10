create database RaceFacerDB;

use RaceFacerDB;

create table Track(
   TrackID int primary key not null,
   [Name] varchar(100),
   Country varchar(60),
   City varchar(60)
);

create table Kart(
   KartID int primary key not null,
   ClassName varchar(50),
   HorsePower decimal(5, 2),
   EngineCapacity int
);

create table DriverStatistics(
   StatiscticsID int primary key not null,
   Points int,
   DrivenDistance decimal(7, 2),
   DrivenTime Time
);

create table RacingLicence(
   LicenceID int primary key not null,
   AffiliatedTrackID int not null,
   FirstName varchar(80),
   LastName varchar(80),
   DateOfBirth date,
   Country varchar(60),
   City varchar(60),
   constraint FKLicence_Track foreign key (AffiliatedTrackID) 
   references Track(TrackID)
);

create table Driver(
   DriverID int primary key not null ,
   LicenceID int not null unique references RacingLicence(LicenceID),
   StatisticsID int not null unique references DriverStatistics(StatiscticsID), 
   Category varchar(20), CHECK(Category in('Beginner', 'Driver', 'Expert', 'Racer'))
);

create table [Session](
   SessionID int primary key not null,
   TrackID int,
   SessionDate date,
   SessionTime time,
   Constraint FK_Session_Track foreign key (TrackID) references Track(TrackID)
);

create table DriverSession(
   DriverID int,
   SessionID int,
   KartID int,
   BestLap decimal(6,3),
   Position int,
   CompletedLaps int,
   GapToLeader decimal(6,3),
   Constraint PK_DriverSession primary key (DriverID, SessionID),
   Constraint FK_Driver foreign key (DriverID) references Driver(DriverID),
   Constraint FK_Session foreign key (SessionID) references [Session](SessionID),
   Constraint FK_Kart foreign key (KartID) references Kart(KartID)
);

create table Ranking(
   RankingID int identity(1,1) primary key not null,
   TrackID int not null unique,
   Constraint FK_Track_Ranking foreign key (TrackID) references Track(TrackID)
);

create table TrackConfiguration(
   ConfigurationID int primary key not null,
   TrackID int not null,
   [Name] varchar(100),
   Lenght decimal(6, 2),
   Turns int,
   constraint FK_TrackConfig_Track foreign key(TrackID) 
   references Track(TrackID)
);

create table KartingProduct(
   ProductID int primary key not null,
   ClassKart varchar(50),
   Duration time,
   Price decimal(8, 2)
);


-- Stored procedure: insert or update a driver's result in a session
-- BestLap and GapToLeader are measured in seconds

go

create procedure usp_SaveDriverSession
   @DriverID int,
   @SessionID int,
   @KartID int,
   @BestLap decimal(6,3),
   @Position int,
   @CompletedLaps int,
   @GapToLeader decimal(6,3)
as
begin
   set nocount on;

   if @BestLap <= 0 or @Position <= 0 or @CompletedLaps < 0 or @GapToLeader < 0
   begin
      ;throw 50001, 'Invalid session result.', 1;
   end;

   if exists(select 1 from DriverSession
             where DriverID = @DriverID and SessionID = @SessionID)
   begin
      update DriverSession
      set KartID = @KartID,
          BestLap = @BestLap,
          Position = @Position,
          CompletedLaps = @CompletedLaps,
          GapToLeader = @GapToLeader
      where DriverID = @DriverID and SessionID = @SessionID;
   end
   else
   begin
      insert into DriverSession
         (DriverID, SessionID, KartID, BestLap, Position, CompletedLaps, GapToLeader)
      values
         (@DriverID, @SessionID, @KartID, @BestLap, @Position, @CompletedLaps, @GapToLeader);
   end;
end;
go

-- Function: best lap of each driver on a track, ranked separately by kart class
-- Optional filters: dates, kart class, driver category, and age during the session

create function fn_GetTrackRanking
(
   @TrackID int,
   @StartDate date,
   @EndDate date,
   @KartClass varchar(50),
   @Category varchar(20),
   @MinAge int,
   @MaxAge int
)
returns table
as
return
(
   select
      best.DriverID,
      rl.FirstName,
      rl.LastName,
      best.ClassName,
      best.BestLap,
      dense_rank() over(partition by best.ClassName order by best.BestLap) as RankingPosition
   from
   (
      select
         ds.DriverID,
         k.ClassName,
         min(ds.BestLap) as BestLap
      from DriverSession ds
      inner join [Session] s on s.SessionID = ds.SessionID
      inner join Kart k on k.KartID = ds.KartID
      inner join Driver d on d.DriverID = ds.DriverID
      inner join RacingLicence rl on rl.LicenceID = d.LicenceID
      cross apply
      (
         select datediff(year, rl.DateOfBirth, s.SessionDate)
                - case when dateadd(year, datediff(year, rl.DateOfBirth, s.SessionDate),
                                    rl.DateOfBirth) > s.SessionDate
                       then 1 else 0 end as DriverAge
      ) ageCalc
      where s.TrackID = @TrackID
        and ds.BestLap > 0
        and (@StartDate is null or s.SessionDate >= @StartDate)
        and (@EndDate is null or s.SessionDate <= @EndDate)
        and (@KartClass is null or k.ClassName = @KartClass)
        and (@Category is null or d.Category = @Category)
        and (@MinAge is null or ageCalc.DriverAge >= @MinAge)
        and (@MaxAge is null or ageCalc.DriverAge <= @MaxAge)
      group by ds.DriverID, k.ClassName
   ) best
   inner join Driver d on d.DriverID = best.DriverID
   inner join RacingLicence rl on rl.LicenceID = d.LicenceID
);
go

-- Trigger: automatically create the 1:1 Ranking record when a Track is added
-- Handles INSERT statements that add multiple tracks at once

create trigger trg_CreateRanking
on Track
after insert
as
begin
   set nocount on;

   insert into Ranking(TrackID)
   select TrackID from inserted;
end;
go

-- Add rankings for any tracks entered before the trigger was created
insert into Ranking(TrackID)
select t.TrackID
from Track t
where not exists
   (select 1 from Ranking r where r.TrackID = t.TrackID);
go

-- Examples (run only after adding the corresponding Track, Driver, Kart and Session):
-- exec usp_SaveDriverSession 1, 1, 1, 54.250, 1, 10, 0.000;
-- select * from fn_GetTrackRanking(1, null, null, null, null, null, null)
-- order by ClassName, RankingPosition, DriverID;
-- select * from Ranking;


insert into Track (TrackID, [Name], Country, City)
values
   (1001, N'Demo Track 01', N'Bulgaria', N'Plovdiv'),
   (1002, N'Demo Track 02', N'Bulgaria', N'Sofia'),
   (1003, N'Demo Track 03', N'Bulgaria', N'Varna'),
   (1004, N'Demo Track 04', N'Bulgaria', N'Burgas'),
   (1005, N'Demo Track 05', N'Bulgaria', N'Ruse'),
   (1006, N'Demo Track 06', N'Bulgaria', N'Stara Zagora'),
   (1007, N'Demo Track 07', N'Bulgaria', N'Pleven'),
   (1008, N'Demo Track 08', N'Bulgaria', N'Veliko Tarnovo'),
   (1009, N'Demo Track 09', N'Bulgaria', N'Blagoevgrad'),
   (1010, N'Demo Track 10', N'Bulgaria', N'Dobrich');

insert into Kart (KartID, ClassName, HorsePower, EngineCapacity)
values
   (1001, N'Senior', 9.00, 270),
   (1002, N'Senior', 9.50, 270),
   (1003, N'Senior', 10.00, 270),
   (1004, N'Junior', 5.50, 160),
   (1005, N'Junior', 6.00, 160),
   (1006, N'Junior', 6.50, 200),
   (1007, N'Pro', 15.00, 390),
   (1008, N'Pro', 16.00, 390),
   (1009, N'Pro', 17.00, 390),
   (1010, N'Senior', 11.00, 300);

insert into DriverStatistics (StatiscticsID, Points, DrivenDistance, DrivenTime)
values
   (1001, 0, 12.50, N'00:24:30'),
   (1002, 0, 18.20, N'00:35:40'),
   (1003, 0, 22.10, N'00:41:15'),
   (1004, 0, 14.40, N'00:29:00'),
   (1005, 0, 9.80, N'00:19:20'),
   (1006, 0, 17.60, N'00:33:15'),
   (1007, 0, 26.30, N'00:47:05'),
   (1008, 0, 10.50, N'00:21:30'),
   (1009, 0, 19.90, N'00:39:10'),
   (1010, 0, 15.70, N'00:31:50');



-- 10 synthetic racing licences, each referencing an existing track.
insert into RacingLicence (LicenceID, AffiliatedTrackID, FirstName, LastName, DateOfBirth, Country, City)
values
   (1001, 1001, N'Martin', N'Dimitrov', N'2002-04-12', N'Bulgaria', N'Plovdiv'),
   (1002, 1002, N'Elena', N'Petrova', N'2004-10-21', N'Bulgaria', N'Sofia'),
   (1003, 1003, N'Georgi', N'Ivanov', N'2001-02-19', N'Bulgaria', N'Varna'),
   (1004, 1004, N'Sofia', N'Nikolova', N'2005-07-04', N'Bulgaria', N'Burgas'),
   (1005, 1005, N'Viktor', N'Georgiev', N'2000-11-15', N'Bulgaria', N'Ruse'),
   (1006, 1006, N'Maria', N'Hristova', N'2006-06-08', N'Bulgaria', N'Stara Zagora'),
   (1007, 1007, N'Daniel', N'Kolev', N'1999-09-25', N'Bulgaria', N'Pleven'),
   (1008, 1008, N'Iva', N'Stoyanova', N'2007-12-30', N'Bulgaria', N'Veliko Tarnovo'),
   (1009, 1009, N'Nikolay', N'Petrov', N'2003-03-10', N'Bulgaria', N'Blagoevgrad'),
   (1010, 1010, N'Raya', N'Todorova', N'2008-05-17', N'Bulgaria', N'Dobrich');

-- 10 drivers; unique 1:1 licence and statistics references.
insert into Driver (DriverID, LicenceID, StatisticsID, Category)
values
   (1001, 1001, 1001, N'Racer'),
   (1002, 1002, 1002, N'Expert'),
   (1003, 1003, 1003, N'Driver'),
   (1004, 1004, 1004, N'Beginner'),
   (1005, 1005, 1005, N'Racer'),
   (1006, 1006, 1006, N'Driver'),
   (1007, 1007, 1007, N'Expert'),
   (1008, 1008, 1008, N'Beginner'),
   (1009, 1009, 1009, N'Racer'),
   (1010, 1010, 1010, N'Driver');

-- 10 configurations; uses the original column spelling 'Lenght'.
insert into TrackConfiguration (ConfigurationID, TrackID, [Name], Lenght, Turns)
values
   (1001, 1001, N'Standard', 780.00, 10),
   (1002, 1002, N'Standard', 920.00, 12),
   (1003, 1003, N'Standard', 650.00, 8),
   (1004, 1004, N'Standard', 1030.00, 13),
   (1005, 1005, N'Standard', 840.00, 11),
   (1006, 1006, N'Standard', 710.00, 9),
   (1007, 1007, N'Standard', 970.00, 14),
   (1008, 1008, N'Standard', 810.00, 10),
   (1009, 1009, N'Standard', 760.00, 9),
   (1010, 1010, N'Standard', 890.00, 11);

-- 10 sessions across five tracks; other five tracks have no sessions yet.
insert into [Session] (SessionID, TrackID, SessionDate, SessionTime)
values
   (1001, 1001, N'2026-03-14', N'10:00:00'),
   (1002, 1001, N'2026-09-20', N'11:00:00'),
   (1003, 1002, N'2026-04-11', N'09:30:00'),
   (1004, 1002, N'2026-10-18', N'15:30:00'),
   (1005, 1003, N'2026-05-16', N'12:00:00'),
   (1006, 1003, N'2026-11-07', N'13:45:00'),
   (1007, 1004, N'2026-06-13', N'10:15:00'),
   (1008, 1004, N'2026-11-14', N'14:20:00'),
   (1009, 1005, N'2026-07-12', N'16:00:00'),
   (1010, 1005, N'2026-11-21', N'10:40:00');

insert into [Session] (SessionID, TrackID, SessionDate, SessionTime)
values
   (1011, 1001, N'2026-03-14', N'10:00:00'),
   (1012, 1004, N'2026-09-20', N'11:00:00'),
   (1013, 1002, N'2026-04-11', N'09:30:00'),
   (1014, 1005, N'2026-10-18', N'15:30:00'),
   (1015, 1003, N'2026-05-16', N'12:00:00'),
   (1016, 1003, N'2026-11-07', N'13:45:00');


-- 30 driver-session results; 3 participating drivers per session; coherent positions and best-lap gaps.
insert into DriverSession (DriverID, SessionID, KartID, BestLap, Position, CompletedLaps, GapToLeader)
values
   (1001, 1001, 1001, 52.100, 2, 10, 0.500),
   (1002, 1001, 1002, 51.600, 1, 11, 0.000),
   (1003, 1001, 1003, 52.800, 3, 9, 1.200),
   (1001, 1002, 1001, 51.300, 1, 12, 0.000),
   (1002, 1002, 1002, 51.900, 2, 10, 0.600),
   (1004, 1002, 1010, 52.400, 3, 9, 1.100),
   (1003, 1003, 1004, 60.500, 2, 10, 0.700),
   (1004, 1003, 1005, 59.800, 1, 11, 0.000),
   (1005, 1003, 1006, 61.200, 3, 8, 1.400),
   (1003, 1004, 1004, 59.400, 1, 12, 0.000),
   (1004, 1004, 1005, 59.900, 2, 10, 0.500),
   (1006, 1004, 1006, 60.600, 3, 9, 1.200),
   (1006, 1005, 1007, 48.200, 2, 10, 0.600),
   (1007, 1005, 1008, 47.600, 1, 11, 0.000),
   (1008, 1005, 1009, 49.100, 3, 9, 1.500),
   (1006, 1006, 1007, 47.300, 1, 12, 0.000),
   (1007, 1006, 1008, 47.900, 2, 10, 0.600),
   (1009, 1006, 1009, 48.700, 3, 9, 1.400),
   (1002, 1007, 1001, 55.500, 2, 10, 0.800),
   (1007, 1007, 1002, 54.700, 1, 11, 0.000),
   (1009, 1007, 1003, 56.200, 3, 9, 1.500),
   (1002, 1008, 1001, 54.100, 1, 12, 0.000),
   (1007, 1008, 1002, 54.400, 2, 11, 0.300),
   (1010, 1008, 1003, 55.100, 3, 9, 1.000),
   (1008, 1009, 1004, 62.800, 2, 10, 0.800),
   (1009, 1009, 1005, 62.000, 1, 11, 0.000),
   (1010, 1009, 1006, 63.400, 3, 9, 1.400),
   (1008, 1010, 1004, 61.700, 1, 12, 0.000),
   (1009, 1010, 1005, 62.100, 2, 11, 0.400),
   (1001, 1010, 1006, 62.900, 3, 9, 1.200);

-- 10 sample karting products. Duration is TIME in the original schema.
insert into KartingProduct (ProductID, ClassKart, Duration, Price)
values
   (1001, N'Senior', N'00:08:00', 18.00),
   (1002, N'Senior', N'00:10:00', 22.00),
   (1003, N'Junior', N'00:10:00', 16.00),
   (1004, N'Junior', N'00:12:00', 19.00),
   (1005, N'Pro', N'00:08:00', 30.00),
   (1006, N'Pro', N'00:10:00', 35.00),
   (1007, N'Senior', N'00:15:00', 29.00),
   (1008, N'Senior', N'00:20:00', 37.00),
   (1009, N'Junior', N'00:15:00', 23.00),
   (1010, N'Pro', N'00:15:00', 49.00);

Select * from KartingProduct